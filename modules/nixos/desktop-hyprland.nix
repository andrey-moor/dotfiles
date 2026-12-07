# modules/nixos/desktop-hyprland.nix -- declarative Hyprland desktop
#
# /etc/xdg/hypr/hyprland.lua is a generated header plus the five checked-in
# files in modules/nixos/hypr, concatenated in the order envs, input,
# looknfeel, windows, bindings. The header carries the monitor line, the
# cursor, the exec-once block and the `theme` table the Lua files read, so no
# colour or program name is written in Lua.
#
# Config format: Lua only. hyprlang (.conf) is deprecated since 0.55 and goes
# away in 0.57.
#
# Sources (read against v0.56.2 on 2026-09-02, before the move to 0.57.2):
#   - https://hypr.land/news/26_lua/ -- "if you don't have a hyprland.lua config
#     file, your old hyprland.conf will be loaded [...] if you do have one,
#     hyprland.lua will be loaded instead", checked once at startup.
#   - https://wiki.hypr.land/Configuring/Start/ and the shipped example config
#     Hyprland/example/hyprland.lua (v0.56.2) -- the hl.* API used below.
#   - src/config/supplementary/jeremy/Jeremy.cpp + hyprutils src/path/Path.cpp:
#     findConfig(name, ext) walks XDG_CONFIG_HOME -> ~/.config -> XDG_CONFIG_DIRS
#     -> /etc/xdg, and Jeremy runs that walk for "lua" *entirely* before "conf".
#     So /etc/xdg/hypr/hyprland.lua is a supported system-wide location -- but
#     note it now outranks a user's ~/.config/hypr/hyprland.conf. To take the
#     config over, a user must create ~/.config/hypr/hyprland.lua.
#   - src/config/lua/bindings/LuaBindingsConfigRules.cpp (hl.monitor fields),
#     LuaBindingsToplevel.cpp (hl.bind key string is split on '+' and trimmed;
#     hl.exec_cmd spawns via /bin/sh -c, so `&&` still works),
#     LuaEventHandler.cpp ("hyprland.start" is its own event, distinct from
#     "config.reloaded" -- that is what makes it exec-once and not exec).
#   - src/config/values/ConfigValues.cpp: cursor:no_hardware_cursors is an int
#     (0/1/2); LuaConfigInt::parse casts a Lua boolean to 0/1, so `true` here
#     means the same thing it did in the .conf.

{
  lib,
  config,
  pkgs,
  user,
  ...
}:

with lib;
let
  cfg = config.modules.nixos.desktop;

  # Lua string literal. Handles the quoting/escaping the Nix values do not.
  luaStr = builtins.toJSON;

  # Command the launcher keybind runs. It reaches the Lua through the generated
  # theme table, so bindings.lua names no program. vicinae comes from
  # home/linux/desktop/launcher.nix, which also keeps fuzzel as the fallback.
  launcher = "vicinae toggle";

  # `monitor` stays the hyprlang 4-field `output,mode,position,scale` line.
  monitorFields = splitString "," cfg.monitor;

  themeData = (import ../../lib/theme.nix { inherit pkgs; }) cfg.theme.name;

  # What greetd runs, instead of start-hyprland directly. Hyprland unsets its
  # variables in the user manager when it exits but leaves
  # hyprland-session.target running. The role units are PartOf
  # graphical-session.target and restart on their own. After a logout they
  # restart against a dead socket until systemd's start limit, and the next
  # login finds them failed (seen 2026-10-09: no bar, no notifications).
  # Stopping graphical-session.target once the compositor returns takes every
  # role unit down with it (they are PartOf it) and hyprland-session.target
  # too (BindsTo). Stopping only hyprland-session.target was tried first and
  # left graphical-session.target up, so the units kept restarting. Units
  # that lose the socket a moment before the stop reaches them end as failed.
  # That is noise and can block their next start, so the failed state is
  # cleared too. The reset covers every failed user unit, which on this
  # single-user host is an accepted trade. Logout and crash take the same
  # path.
  sessionCommand = pkgs.writeShellScript "hyprland-session" ''
    ${config.programs.hyprland.package}/bin/start-hyprland "$@"
    status=$?
    systemctl --user stop graphical-session.target
    systemctl --user reset-failed
    exit "$status"
  '';

  # Flat attrset -> a one-line Lua table literal. Only used for colours.
  luaTable =
    attrs: "{ " + concatStringsSep ", " (mapAttrsToList (k: v: "${k} = ${luaStr v}") attrs) + " }";

  # The autologin session at boot (initial_session below) starts locked.
  # start-hyprland passes everything after `--` to Hyprland
  # (start/src/main.cpp). --locked-cmd makes Hyprland lock the session before
  # it runs any client or exec, then spawn the locker (src/main.cpp,
  # src/Compositor.cpp, initServer). If hyprlock fails to start, the session
  # stays locked with no way in. If Hyprland crashes while locked,
  # start-hyprland starts it again with --locked (start/src/core/Instance.cpp).
  lockedSessionCommand = "${sessionCommand} -- --locked-cmd ${getExe pkgs.hyprlock}";

  execOnce = [
    # Hand the session to systemd: greetd-launched Hyprland does not activate
    # graphical-session.target by itself, and user units WantedBy it (wayvnc)
    # otherwise stay dead. DISPLAY is for user units that talk to XWayland.
    "dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE && systemctl --user start hyprland-session.target"
  ]
  ++ cfg.extraExecOnce;

  # `theme` and `rgba` are Lua globals on purpose: the checked-in files in
  # modules/nixos/hypr are plain chunks appended below this header, and a local
  # would not reach them.
  luaHeader = ''
    -- Generated by modules/nixos/desktop-hyprland.nix from themes/${themeData.name}.
    -- Copy to ~/.config/hypr/hyprland.lua to take it over (a user .conf will
    -- NOT win over this file; Hyprland looks for every .lua before any .conf).
    theme = {
        name = ${luaStr themeData.name},
        mode = ${luaStr themeData.mode},
        cursor_size = ${toString cfg.theme.cursorSize},
        terminal = ${luaStr cfg.terminal},
        launcher = ${luaStr launcher},
        colors = ${luaTable themeData.colors},
    }

    -- Palette entries are "#rrggbb" and Hyprland wants "rgba(rrggbbaa)".
    function rgba(hex, alpha) return "rgba(" .. hex:sub(2) .. alpha .. ")" end

    hl.monitor({
        output   = ${luaStr (elemAt monitorFields 0)},
        mode     = ${luaStr (elemAt monitorFields 1)},
        position = ${luaStr (elemAt monitorFields 2)},
        scale    = ${luaStr (elemAt monitorFields 3)},
    })

    hl.config({
        cursor = {
            -- aquamarine ignores WLR_NO_HARDWARE_CURSORS; this is the replacement.
            -- Software cursors are drawn into the frame, so wayvnc captures
            -- the pointer with the picture.
            no_hardware_cursors = true,
        },
    })

    -- hyprland.start fires once per compositor launch (a config reload raises
    -- config.reloaded instead), so this is the exec-once equivalent.
    hl.on("hyprland.start", function()
    ${concatMapStringsSep "\n" (c: "    hl.exec_cmd(${luaStr c})") execOnce}
    end)
  '';

  luaFiles = [
    "envs.lua"
    "input.lua"
    "looknfeel.lua"
    "windows.lua"
    "bindings.lua"
  ];

  luaConfig =
    luaHeader
    + concatMapStringsSep "\n" (f: "\n-- ${f}\n" + builtins.readFile (./hypr + "/${f}")) luaFiles;
in
{
  imports = [ ./desktop-theme.nix ];

  options.modules.nixos.desktop = {
    monitor = mkOption {
      type = types.str;
      description = "Monitor as the hyprlang `output,mode,position,scale` line. No default: every host states the output it draws on.";
    };

    terminal = mkOption {
      type = types.str;
      default = "alacritty";
      description = "Terminal the Hyprland keybind launches, reaching bindings.lua through the generated theme table. The default stays alacritty, and a host sets another terminal only once that terminal is proven on its graphics stack.";
    };

    extraExecOnce = mkOption {
      type = types.listOf types.str;
      default = [ ];
      description = "Extra commands run once at compositor start, after the session start. The autologin session is already locked by then. Lets a host add autostarts, such as creating its headless output, without this module knowing about them.";
    };
  };

  config = {
    assertions = [
      {
        assertion = length monitorFields == 4;
        message = "modules.nixos.desktop.monitor must be `output,mode,position,scale`; got ${cfg.monitor}";
      }
    ];

    # Hyprland 0.56 ships no systemd session target, so define the one the
    # exec-once above starts. Binding graphical-session.target lets user units
    # WantedBy it (wayvnc) start with the compositor and stop with it.
    systemd.user.targets.hyprland-session = {
      unitConfig = {
        Description = "Hyprland compositor session";
        Documentation = [ "man:systemd.special(7)" ];
        BindsTo = [ "graphical-session.target" ];
        Wants = [ "graphical-session-pre.target" ];
        After = [ "graphical-session-pre.target" ];
      };
    };

    # A 2x monitor scale gets a larger cursor. Any other scale keeps the theme module's 24.
    modules.nixos.desktop.theme.cursorSize = mkDefault (
      if elemAt monitorFields 3 == "2" then 32 else 24
    );

    programs.hyprland.enable = true;

    services.greetd = {
      enable = true;
      # The first session of each boot starts without a login, so a restart
      # brings the desktop back with nobody at the machine. It starts locked
      # (lockedSessionCommand above). After a logout tuigreet asks.
      settings.initial_session = {
        command = lockedSessionCommand;
        inherit user;
      };
      settings.default_session = {
        command = "${lib.getExe pkgs.tuigreet} --time --remember --cmd ${sessionCommand}";
        user = "greeter";
      };
    };

    # NumLock on for the text consoles. tuigreet runs on tty1, where NumLock is
    # off by default, while input.lua turns it on inside the session. Digits
    # typed on the numeric keypad would then work at the lock screen and fail
    # at the greeter.
    systemd.services.console-numlock = {
      description = "NumLock on for the text consoles";
      wantedBy = [ "multi-user.target" ];
      before = [ "greetd.service" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        for tty in /dev/tty[1-6]; do
          ${pkgs.kbd}/bin/setleds -D +num < "$tty"
          ${pkgs.kbd}/bin/setleds +num < "$tty"
        done
      '';
    };

    # The session's auth agent is home-manager's hyprpolkitagent
    # (home/linux/desktop/polkit.nix), which needs the daemon running.
    security.polkit.enable = true;

    # Lockers get their own PAM services. programs.hyprlock would do this too,
    # but it also force-enables the system hypridle unit, and idle has one
    # owner here, home-manager's services.hypridle.
    security.pam.services.hyprlock = { };
    security.pam.services.swaylock = { };

    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
    };

    # config/alacritty/alacritty.toml asks for the nerd font family by name.
    # Noto covers everything else, including CJK and emoji.
    fonts.packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
      font-awesome
    ];

    fonts.fontconfig.defaultFonts = {
      monospace = [ "JetBrainsMono Nerd Font" ];
      sansSerif = [ "Noto Sans" ];
      serif = [ "Noto Serif" ];
      emoji = [ "Noto Color Emoji" ];
    };

    # programs.hyprland.enable already enables the portal and adds both
    # xdg-desktop-portal-hyprland and xdg-desktop-portal-gtk (nixpkgs
    # programs/wayland/wayland-session.nix), so listing either here would
    # duplicate it. Only the preference order is ours.
    xdg.portal.config.hyprland.default = [
      "hyprland"
      "gtk"
    ];

    # The terminal name is this module's option, so the desktop file id that
    # home-manager's xdg-terminal-exec needs is derived here.
    home-manager.sharedModules = [
      {
        modules.desktop.terminalDesktopEntry =
          if cfg.terminal == "ghostty" then "com.mitchellh.ghostty.desktop" else "Alacritty.desktop";
      }
    ];

    environment.systemPackages = with pkgs; [
      # home/shell/alacritty.nix ships config only (the binary comes from the
      # distro on the other Linux hosts), so NixOS has to provide the binary.
      alacritty
      wl-clipboard
      mesa-demos # glxinfo -B is the GPU acceptance check
    ];

    # /etc/xdg is the last stop in hyprutils' config search, so a user config
    # of the same format still wins if one is created.
    environment.etc."xdg/hypr/hyprland.lua".text = luaConfig;
  };
}
