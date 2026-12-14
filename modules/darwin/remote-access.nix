# modules/darwin/remote-access.nix -- reach this Mac while away from it
#
# For an iPad that uses this Mac over Tailscale while the Mac stays home.
# Remote Login is declared in the host file. This adds the rest:
#
#   * Screen Sharing. Apple's own VNC server, signed in with the macOS account.
#     nix-darwin has no option for it, so this follows how nix-darwin's
#     openssh module switches Remote Login on. It listens on every interface,
#     so it is reachable from the tailnet and the local network. Loaded this
#     way it only watches: macOS grants screen capture and input only when a
#     person turns it on in System Settings. That stays a manual step
#     (docs/new-mac.md), and `just doctor` checks both grants.
#   * No sleep on power. Tailscale cannot wake a sleeping Mac. Battery
#     settings stay as they are. A MacBook still sleeps when its lid closes
#     without an external display.
#   * No automatic macOS install. An update restarts the Mac, and after a
#     restart FileVault waits for its password before Tailscale starts. The
#     update is still downloaded and offered.

{ lib, ... }:

{
  # workstation.nix turns it on for every workstation. This role wins.
  system.defaults.SoftwareUpdate.AutomaticallyInstallMacOSUpdates = lib.mkForce false;

  system.activationScripts.postActivation.text = lib.mkAfter ''
    if ! launchctl print system/com.apple.screensharing > /dev/null 2>&1; then
      echo "remote-access: turning on Screen Sharing" >&2
      launchctl enable system/com.apple.screensharing
      launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.screensharing.plist || true
    fi
    pmset -c sleep 0
  '';
}
