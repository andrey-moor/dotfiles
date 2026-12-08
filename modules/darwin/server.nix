# modules/darwin/server.nix -- a headless Mac server
#
# A server Mac's host file imports default.nix (every Mac) and this file. It
# gets the headless home-manager base, no Homebrew and no GUI apps.
#
# Not declared here:
#   * FileVault. With FileVault on, a Mac waits at the unlock screen after a
#     power cut, so the restart setting below does not bring it back by
#     itself. This was not checked against an Apple source.
#   * The application firewall (networking.applicationFirewall). Its value is
#     the owner's decision.

{
  config,
  ...
}:

let
  user = config.system.primaryUser;
in
{
  # Never sleep, and start again after a power failure. Not every Mac supports
  # the restart setting.
  power.sleep.computer = "never";
  power.restartAfterPowerFailure = true;

  # Remote Login: Apple's own sshd, started through launchd.
  services.openssh.enable = true;

  home-manager.users.${user}.imports = [
    ../../home/base.nix
  ];
}
