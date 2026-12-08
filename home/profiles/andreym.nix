# home/profiles/andreym.nix -- User-specific configuration for andreym
#
# Imported by home/base.nix: every host is this user's.

{
  config = {
    # Git identity for this user. Commit signing through 1Password is in
    # home/shell/onepassword.nix, which workstations import (home/core.nix).
    modules.shell.git = {
      userName = "Andrey Moor";
      userEmail = "m@andreym.com";
    };

    # Per-org git identity + signing key (1Password SSH keys)
    programs.git.includes = [
      {
        condition = "gitdir:~/Documents/microsoft/";
        contents = {
          user.email = "amoor@microsoft.com";
          user.signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJIvYOLXV0u6EZgw96emCgaMBCYGQLkiW7lJKmYZTfc/";
          url."git@github.com-microsoft:".insteadOf = "git@github.com:";
        };
      }
      {
        condition = "gitdir:~/Documents/linkedin/";
        contents = {
          user.email = "amoor@linkedin.com";
          user.signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJtI2UYmOcRkM+PrENRzpRB+4Nzj1Xj8/7tsXfHelBhY";
          url."git@github.com-linkedin:".insteadOf = "git@github.com:";
        };
      }
    ];
  };
}
