# modules/darwin/screen-sharing.nix -- macOS Screen Sharing, on
#
# Apple's own VNC server, so an iPad or another Mac on the tailnet can show
# this Mac's desktop. It signs in with the macOS account, not a separate VNC
# password, and nothing here sets one. nix-darwin has no option for it, so
# this follows how nix-darwin's openssh module switches Remote Login on.
#
# It listens on every interface. Reaching it from outside needs the tailnet
# or the local network, the same as Remote Login.

{ lib, ... }:

{
  system.activationScripts.postActivation.text = lib.mkAfter ''
    if ! launchctl print system/com.apple.screensharing > /dev/null 2>&1; then
      echo "screen-sharing: turning on Screen Sharing" >&2
      launchctl enable system/com.apple.screensharing
      launchctl bootstrap system /System/Library/LaunchDaemons/com.apple.screensharing.plist || true
    fi
  '';
}
