# home/linux/wayvnc.nix -- WayVNC server for Wayland remote access
#
# Provides VNC server for wlroots-based compositors (Hyprland).
# Uses password auth for macOS Screen Sharing compatibility.
# The resolution scripts live in wayvnc-resolution.nix (the Arch host only).

{
  lib,
  config,
  pkgs,
  ...
}:

with lib;
let
  cfg = config.modules.linux.wayvnc;

  port = 5900;
  # 120 avoids a bottleneck at 60 fps.
  maxFps = 120;

  # Wrap wayvnc with nixGL for GPU support on the Arch host. On NixOS nixGL
  # is not configured, and config.lib.nixGL.wrap returns the package as is.
  wayvncPkg = if cfg.gpu then config.lib.nixGL.wrap pkgs.wayvnc else pkgs.wayvnc;

  # Render the wayvnc config at service start so the password never
  # enters the nix store (the config file contains it in plaintext).
  renderConfig = pkgs.writeShellScript "wayvnc-render-config" ''
    set -euo pipefail
    dir="${config.xdg.configHome}/wayvnc"
    mkdir -p "$dir"
    umask 077
    rm -f "$dir/config"
    {
      echo "address=${cfg.address}"
      echo "port=${toString port}"
      echo "enable_auth=true"
      echo "username=${config.home.username}"
      echo "password=$(cat "${cfg.passwordFile}")"
      echo "rsa_private_key_file=${config.xdg.configHome}/wayvnc/rsa_key.pem"
      echo "relax_encryption=true"
    } > "$dir/config"
  '';

in
{
  options.modules.linux.wayvnc = {
    passwordFile = mkOption {
      type = types.path;
      description = "Path to a file containing the VNC password (e.g. a sops secret). Read at service start; never enters the nix store.";
    };

    address = mkOption {
      type = types.str;
      description = "Address to bind to";
    };

    monitor = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Output wayvnc captures, by its name in `hyprctl monitors`, passed as --output. Null lets wayvnc take the first output.";
    };

    gpu = mkOption {
      type = types.bool;
      default = true;
      description = "Enable GPU features (H.264 hardware encoding). Disable for VMs without DRM/DMA-BUF support.";
    };

    renderCursor = mkOption {
      type = types.bool;
      default = false;
      description = "Enable overlay cursor rendering";
    };
  };

  config = mkIf pkgs.stdenv.hostPlatform.isLinux {
    home.packages = [
      wayvncPkg
    ];

    # Generate RSA key if missing (traditional format required by wayvnc/nettle)
    home.activation.wayvncKey = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ ! -f "${config.xdg.configHome}/wayvnc/rsa_key.pem" ]; then
        mkdir -p "${config.xdg.configHome}/wayvnc"
        ${pkgs.openssl}/bin/openssl genrsa -traditional -out "${config.xdg.configHome}/wayvnc/rsa_key.pem" 4096
      fi
    '';

    systemd.user.services.wayvnc = {
      Unit = {
        Description = "WayVNC - VNC server for Wayland";
        After = [
          "graphical-session.target"
          "sops-nix.service"
        ];
        Wants = [ "sops-nix.service" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        # A hand-started wayvnc-headless.service (systemd-run) holds the
        # control socket $XDG_RUNTIME_DIR/wayvncctl, so this unit would
        # crash-loop. Skip the start while it runs. A skipped ExecCondition
        # does not trigger Restart=always. Only the Arch host has that unit.
        # On NixOS the condition always passes. Delete it with the Arch host.
        ExecCondition = "${pkgs.bash}/bin/sh -c '! ${pkgs.systemd}/bin/systemctl --user --quiet is-active wayvnc-headless.service'";
        ExecStartPre = "${renderConfig}";
        ExecStart =
          "${wayvncPkg}/bin/wayvnc"
          + optionalString (cfg.monitor != null) " --output=${cfg.monitor}"
          + optionalString cfg.gpu " --gpu"
          + optionalString cfg.renderCursor " --render-cursor"
          + " --max-fps=${toString maxFps}";
        # wayvnc exits 0 (clean) when its captured output is removed (e.g. monitor
        # powered off), so "on-failure" never restarts it. Use "always" so it
        # self-heals once an output is available again.
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
