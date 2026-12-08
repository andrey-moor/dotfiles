# home/profiles/andreym.nix -- User-specific configuration for andreym
#
# Imported by home/base.nix: every host is this user's.

{
  config = {
    # Git identity for this user. Commit signing through 1Password and the
    # per-org identities are in home/shell/onepassword.nix, which workstations
    # import (home/core.nix).
    modules.shell.git = {
      userName = "Andrey Moor";
      userEmail = "m@andreym.com";
    };
  };
}
