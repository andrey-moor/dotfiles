# modules/darwin/time-machine.nix -- what Time Machine leaves out
#
# Every workstation Mac imports this through workstation.nix. The paths
# below are excluded on every workstation. A host adds its own with the two
# options. Choosing the backup disk stays manual, see docs/new-mac.md.
#
# Each switch runs scripts/time-machine, which excludes every declared path
# that exists with `tmutil addexclusion -p` (a fixed-path exclusion, root and
# Full Disk Access). A path already excluded is left alone, and nothing is
# ever un-excluded: removing a path here does not bring it back into the
# backup. `sudo tmutil removeexclusion -p <path>` does that.
#
# asimov, from Homebrew because nixpkgs lacks it, excludes dependency and
# build folders (node_modules, target, .venv) found next to their manifest.
# It runs once a day as the user, as its formula's service and its own
# installer set it up.

{ config, lib, ... }:

let
  user = config.system.primaryUser;
  inherit (config.users.users.${user}) home;
  cfg = config.modules.darwin.timeMachine;

  spec = builtins.toFile "time-machine.json" (
    builtins.toJSON {
      inherit home;
      paths = cfg.excludePaths;
      contentsExcept = cfg.excludeContentsExcept;
      nested = cfg.excludeNested;
    }
  );
in
{
  options.modules.darwin.timeMachine = {
    excludePaths = lib.mkOption {
      type = with lib.types; listOf str;
      default = [ ];
      description = "Paths under the primary user's home that Time Machine leaves out.";
    };
    excludeContentsExcept = lib.mkOption {
      type = with lib.types; attrsOf (listOf str);
      default = { };
      description = ''
        A folder under the primary user's home, mapped to the top-level names
        it keeps. Every other top-level entry of that folder is left out.
        Entries made after a switch are left out at the next switch.
      '';
    };

    excludeNested = lib.mkOption {
      type = with lib.types; attrsOf (listOf str);
      default = { };
      description = ''
        A folder under the primary user's home, mapped to relative paths that
        are left out wherever they occur below it, up to five levels deep.
        Folders made after a switch are left out at the next switch.
      '';
    };
  };

  config = {
    modules.darwin.timeMachine.excludePaths = [
      ".lmstudio/models"
      ".tart"
      "Library/Group Containers/HUAQ24HBR6.dev.orbstack"
      "OrbStack"
      ".cache"
      ".npm"
      # Throwaway work, by convention on every Mac.
      "scratch"
    ];

    # Agent worktrees. Their commits live in the repository's .git.
    modules.darwin.timeMachine.excludeNested.Documents = [ ".claude/worktrees" ];

    # After home-manager's activation, so folders it creates are excluded too.
    system.activationScripts.postActivation.text = lib.mkAfter ''
      /bin/bash ${../../scripts/time-machine} apply ${spec} || true
    '';

    homebrew.brews = [ "asimov" ];

    launchd.user.agents.asimov.serviceConfig = {
      ProgramArguments = [ "/opt/homebrew/bin/asimov" ];
      StartInterval = 86400;
    };
  };
}
