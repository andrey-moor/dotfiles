# modules/darwin/containers.nix -- containers on the Mac, as one Compose project
#
# config/containers/compose.yaml lists the services. OrbStack runs them. One
# launchd agent applies the file at login, and `just gateway-up` applies it by
# hand after a change.
#
# The Compose directory is copied into the Nix store and used from there, so an
# edit needs `just switch`. That is deliberate: the store is readable by every
# process, while the repo sits under ~/Documents, which macOS guards per app.
#
# What cannot be in a container: the model server. No container on macOS can
# use the Apple GPU, so LM Studio runs on the host and the gateway reaches it at
# host.docker.internal. Its server is started here too.
#
# The role's names are not tied to a host, so another Mac can import this
# file. config/containers/names.json holds them: the agent's label, the
# secrets file, the log and the Docker CLI. This file, home/dev/codex-gateway.nix,
# scripts/gateway and scripts/doctor read them from there. Its "old" entry is
# the names this role had on behemoth before 2026-12. Only scripts/doctor reads
# it, to list what the move left behind. Delete it once behemoth has moved.
# The Compose project name is in compose.yaml.

{
  config,
  lib,
  pkgs,
  ...
}:

let
  user = config.system.primaryUser;
  inherit (config.users.users.${user}) home;

  composeDir = ../../config/containers;
  names = lib.importJSON ../../config/containers/names.json;
  envFile = "${home}/${names.envFile}";
  logFile = "${home}/${names.logFile}";

  # Both CLIs are called inside their app bundles. The links in
  # /usr/local/bin exist only after a button in each app was clicked.
  inherit (names) docker;
  tailscale = "/Applications/Tailscale.app/Contents/MacOS/Tailscale";

  up = pkgs.writeShellScript "containers-up" ''
    set -u
    say() { echo "$(date '+%F %T') $*"; }

    if [ ! -r ${envFile} ]; then
      say "no ${envFile}. Run 'just gateway-secrets' once, then 'just gateway-up'."
      exit 0
    fi

    # At login OrbStack and Tailscale start in no fixed order. Wait for both.
    # Docker is needed. Without Tailscale the gateway still serves this Mac.
    for _ in $(seq 1 60); do
      ${docker} info >/dev/null 2>&1 && break
      sleep 5
    done
    ${docker} info >/dev/null 2>&1 || { say "Docker is not running, giving up"; exit 1; }

    TAILSCALE_IP=
    for _ in $(seq 1 24); do
      TAILSCALE_IP=$(${tailscale} ip -4 2>/dev/null | head -1) && [ -n "$TAILSCALE_IP" ] && break
      sleep 5
    done
    export TAILSCALE_IP GATEWAY_ENV_FILE=${envFile}

    set -- -f ${composeDir}/compose.yaml
    if [ -n "$TAILSCALE_IP" ]; then
      set -- "$@" -f ${composeDir}/compose.tailnet.yaml
    else
      say "Tailscale has no address. Serving this Mac only. Run 'just gateway-up' once it has one."
    fi

    say "applying $*"
    ${docker} compose "$@" up -d --wait --wait-timeout 180 --remove-orphans
  '';
in
{
  homebrew.casks = [ "orbstack" ];

  # OrbStack runs amd64 images through Rosetta (`orbctl config show` prints
  # `rosetta: true`). nix-darwin has no option for Rosetta, so the switch
  # installs it when an x86_64 binary cannot run.
  system.activationScripts.extraActivation.text = ''
    if ! /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null; then
      echo "installing Rosetta..." >&2
      /usr/sbin/softwareupdate --install-rosetta --agree-to-license
    fi
  '';

  # A switch loads this agent before it removes an agent the new
  # configuration no longer has (nix-darwin, modules/system/launchd.nix).
  # RunAtLoad then applies the Compose file at once if the secrets file
  # exists. hosts/behemoth/README.md, "Moving to the role's names", gives the
  # order for a Mac that ran this role under other names.
  launchd.user.agents.containers = {
    command = up;
    serviceConfig = {
      Label = names.label;
      RunAtLoad = true;
      KeepAlive = false;
      StandardOutPath = logFile;
      StandardErrorPath = logFile;
    };
  };

  # LM Studio's server, headless. `lms` wakes the background service and
  # returns, so this is a one-shot. It listens on this Mac only. The gateway is
  # what other machines talk to. Models load on first request and unload after
  # the idle time set in LM Studio.
  launchd.user.agents.lmstudio-server = {
    command = "${home}/.lmstudio/bin/lms server start --port 1234 --bind 127.0.0.1";
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = false;
      StandardOutPath = "${home}/Library/Logs/lmstudio-server.log";
      StandardErrorPath = "${home}/Library/Logs/lmstudio-server.log";
    };
  };

  # Codex profiles for this gateway. They come with the role, so a Mac
  # without the gateway gets no profiles that point at it.
  home-manager.users.${user}.imports = [ ../../home/dev/codex-gateway.nix ];
}
