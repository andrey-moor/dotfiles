# modules/nixos/containers.nix -- Docker, rootful unless the binding flips it
#
# Rootful, as rocinante ran it under Arch with k3d clusters. Whether k3d works
# under rootless Docker there was never checked. The docker group is
# root-equivalent: anyone in it can mount / into a container. Set rootful =
# false below for rootless Docker instead.
{
  lib,
  config,
  user,
  ...
}:

with lib;
let
  cfg = {
    # true runs the rootful daemon and puts the user in the docker group
    # instead of rootless Docker.
    rootful = true;
  };
in
{
  config = {
    virtualisation.docker.rootless = mkIf (!cfg.rootful) {
      enable = true;
      setSocketVariable = true;
    };
    # setSocketVariable alone only reaches POSIX login shells, through
    # /etc/profile. greetd starts Hyprland without one and nushell never reads
    # it, so the session and everything the key map launches had no socket. The
    # same variable from pam_env covers the whole session. pam_env runs before
    # pam_systemd (order 10100 against 12000), so XDG_RUNTIME_DIR does not
    # exist yet and the path has to be literal, which is what the fixed uid in
    # base.nix is for.
    environment.sessionVariables.DOCKER_HOST =
      mkIf (!cfg.rootful)
        "unix:///run/user/${toString config.users.users.${user}.uid}/docker.sock";

    virtualisation.docker.enable = cfg.rootful;
    users.users.${user} = {
      extraGroups = mkIf cfg.rootful [ "docker" ];
      # isNormalUser already defaults this to true on this nixpkgs, as long as
      # no subUid/subGid range is set by hand. Said here because rootless
      # Docker cannot start without the /etc/subuid and /etc/subgid entries.
      autoSubUidGidRange = true;
    };
  };
}
