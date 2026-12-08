# home/shell/git.nix -- Git configuration (home-manager)

{
  lib,
  config,
  pkgs,
  ...
}:

with lib;
let
  cfg = config.modules.shell.git;

  # GCM wrapper: sets env vars for device code flow + credential cache,
  # and redirects GIT_CONFIG_GLOBAL to a writable file so GCM can cache
  # Azure AD authority info (it runs `git config --global` internally).
  # The writable file includes the nix-managed config via [include].
  gcm-azure = pkgs.writeShellScript "git-credential-manager-azure" ''
    export GCM_CREDENTIAL_STORE=cache
    export GCM_MSAUTH_FLOW=auto
    export GCM_AZREPOS_CREDENTIALTYPE=oauth

    gcm_config="$HOME/.config/git/gcm-config"
    nix_config="$HOME/.config/git/config"
    if [ ! -f "$gcm_config" ]; then
      printf '[include]\n\tpath = %s\n' "$nix_config" > "$gcm_config"
    fi
    export GIT_CONFIG_GLOBAL="$gcm_config"

    exec ${pkgs.git-credential-manager}/bin/git-credential-manager "$@"
  '';
in
{
  # The identity is set once, in home/profiles/andreym.nix. home/dev/jj.nix
  # reads it too. Signing is set in home/shell/onepassword.nix.
  options.modules.shell.git = {
    userName = mkOption {
      type = types.str;
    };
    userEmail = mkOption {
      type = types.str;
    };
  };

  config = {
    programs.git = {
      enable = true;
      lfs.enable = true;

      settings = {
        user = {
          name = cfg.userName;
          email = cfg.userEmail;
        };
        init.defaultBranch = "main";
        pull.rebase = true;
        push.autoSetupRemote = true;
        core.autocrlf = "input";
        diff.algorithm = "histogram";
        merge.conflictStyle = "diff3";
        credential."https://dev.azure.com" = {
          useHttpPath = true;
          helper = toString gcm-azure;
        };
        alias = {
          st = "status";
          co = "checkout";
          br = "branch";
          ci = "commit";
          lg = "log --oneline --graph --decorate";
        };
      };
    };

    home.packages = with pkgs; [
      gh # GitHub CLI
      git-crypt # Transparent file encryption
    ];
  };
}
