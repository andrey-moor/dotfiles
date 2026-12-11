# home/linux/wayvnc-headless.nix -- the headless output VNC on the Arch host
#
# rocinante has no monitor. wayvnc (wayvnc.nix) serves the Hyprland output
# VNC, which hosts/rocinante/arch.nix names in modules.linux.wayvnc.monitor.
# This user unit creates that output at each graphical login.
#
# Omarchy owns ~/.config/hypr and replaces its files when it upgrades, so the
# output is not made by a line in the Hyprland config. The unit runs after
# graphical-session.target, which uwsm reaches in the Omarchy 3 session and in
# the Omarchy 4 session alike. `hyprctl output create headless` is a command,
# not config, so it works the same under the hyprlang config of Omarchy 3 and
# the Lua config of Omarchy 4. The script calls the system hyprctl, so its
# version always matches the running Hyprland.
#
# The NixOS host makes the same output with an exec-once in
# hosts/rocinante/common.nix and does not import this file.

{
  pkgs,
  ...
}:

let
  name = "VNC";

  createOutput = pkgs.writeShellApplication {
    name = "hypr-headless-output";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    text = ''
      hyprctl=/usr/bin/hyprctl

      # hyprctl finds the compositor through HYPRLAND_INSTANCE_SIGNATURE, which
      # uwsm puts into the user manager's environment. Without it, take the
      # first running instance.
      hc() {
        if [ -n "''${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
          "$hyprctl" "$@"
        else
          "$hyprctl" -i 0 "$@"
        fi
      }

      # Prints true or false when Hyprland answers, and fails when it does not.
      has_output() {
        local monitors
        monitors=$(hc -j monitors all 2> /dev/null) || return 1
        jq -e 'type == "array"' <<< "$monitors" > /dev/null 2>&1 || return 1
        jq -r 'any(.[]; .name == "${name}")' <<< "$monitors"
      }

      # The target can be reached a moment before Hyprland answers on its
      # socket, so ask for up to 30 seconds.
      for _ in $(seq 30); do
        if state=$(has_output); then
          if [ "$state" = true ]; then
            echo "output ${name} exists"
            exit 0
          fi
          hc output create headless ${name}
          if [ "$(has_output)" = true ]; then
            echo "output ${name} created"
            exit 0
          fi
          echo "hyprctl did not create output ${name}" >&2
          exit 1
        fi
        sleep 1
      done
      echo "no Hyprland answered within 30 seconds" >&2
      exit 1
    '';
  };
in
{
  home.packages = [ createOutput ];

  systemd.user.services.hypr-headless-output = {
    Unit = {
      Description = "Hyprland headless output ${name} for wayvnc";
      After = [ "graphical-session.target" ];
      # Stops with the session, so the next login runs it again.
      PartOf = [ "graphical-session.target" ];
      Before = [ "wayvnc.service" ];
    };
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${createOutput}/bin/hypr-headless-output";
      TimeoutStartSec = 60;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
