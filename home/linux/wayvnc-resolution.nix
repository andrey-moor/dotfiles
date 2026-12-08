# home/linux/wayvnc-resolution.nix -- resolution scripts for rocinante's VNC
#
# cycle-resolution and set-resolution switch the monitor between its native
# mode and a remote-friendly one. They call `hyprctl keyword monitor`, which
# only a legacy hyprlang config accepts. Rocinante's Omarchy Hyprland has one.
# The Lua config from modules/nixos/desktop-hyprland.nix rejects it, so the
# NixOS host does not import this file. There wayvnc captures a headless
# output, and a VNC client resizes that output itself. This file goes when the
# Arch host goes.

{
  lib,
  pkgs,
  ...
}:

with lib;
let
  # The physical monitor on the Arch install.
  monitor = "HDMI-A-1";

  # Native 4K, and the remote-friendly mode `set-resolution remote` picks.
  nativeResolution = "3840x2160@60";
  remoteResolution = "1920x1080@60";

  # Resolution cycle script - rotates through options
  cycleResolution = pkgs.writeShellScriptBin "cycle-resolution" ''
    MONITOR="${monitor}"
    STATE_FILE="$HOME/.cache/resolution-index"

    # Resolution options to cycle through
    RESOLUTIONS=(
      "${nativeResolution}"    # Native 4K
      "${remoteResolution}"    # Remote-friendly
    )

    # Get current index
    INDEX=0
    if [[ -f "$STATE_FILE" ]]; then
      INDEX=$(cat "$STATE_FILE")
    fi

    # Next index
    NEXT=$(( (INDEX + 1) % ''${#RESOLUTIONS[@]} ))
    echo "$NEXT" > "$STATE_FILE"

    RES="''${RESOLUTIONS[$NEXT]}"
    echo "Switching to: $RES"
    hyprctl keyword monitor "$MONITOR,$RES,0x0,1"
  '';

  # Set specific resolution
  setResolution = pkgs.writeShellScriptBin "set-resolution" ''
    MONITOR="${monitor}"
    if [[ -z "$1" ]]; then
      echo "Usage: set-resolution <resolution>"
      echo "Examples:"
      echo "  set-resolution 3840x2160@60"
      echo "  set-resolution 1920x1080@60"
      echo "  set-resolution native"
      echo "  set-resolution remote"
      exit 1
    fi

    case "$1" in
      native) RES="${nativeResolution}" ;;
      remote) RES="${remoteResolution}" ;;
      *) RES="$1" ;;
    esac

    echo "Setting resolution: $RES"
    hyprctl keyword monitor "$MONITOR,$RES,0x0,1"
  '';
in
{
  config = mkIf pkgs.stdenv.hostPlatform.isLinux {
    home.packages = [
      cycleResolution
      setResolution
    ];
  };
}
