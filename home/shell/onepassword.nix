# home/shell/onepassword.nix -- 1Password SSH agent integration
# Uses 1Password for SSH auth and git commit signing instead of gpg-agent/YubiKey
#
# The three public keys are written once, below. Every use in this file reads
# them from there: commit signing, the per-org git identities, the key stubs
# for ssh and the allowed signers.

{
  pkgs,
  ...
}:

let
  # Public keys of the 1Password items "GitHub Personal", "GitHub Microsoft"
  # and "GitHub LinkedIn". Not secret.
  keys = {
    personal = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICdtwwW6A7j8vesJzYxp06VugC0Go+q1rBCbTXbCzSfs";
    microsoft = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJIvYOLXV0u6EZgw96emCgaMBCYGQLkiW7lJKmYZTfc/";
    linkedin = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJtI2UYmOcRkM+PrENRzpRB+4Nzj1Xj8/7tsXfHelBhY";
  };
in
{
  # 1Password CLI
  home.packages = with pkgs; [ _1password-cli ];

  # Commit and tag signing with the personal key, through the 1Password app.
  programs.git.signing = {
    key = keys.personal;
    signByDefault = true;
    format = "ssh";
    signer =
      if pkgs.stdenv.hostPlatform.isDarwin then
        "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
      else
        "/opt/1Password/op-ssh-sign";
  };
  programs.git.settings.tag.gpgSign = true;

  # Per-org git identity + signing key (1Password SSH keys)
  programs.git.includes = [
    {
      condition = "gitdir:~/Documents/microsoft/";
      contents = {
        user.email = "amoor@microsoft.com";
        user.signingKey = keys.microsoft;
        url."git@github.com-microsoft:".insteadOf = "git@github.com:";
      };
    }
    {
      condition = "gitdir:~/Documents/linkedin/";
      contents = {
        user.email = "amoor@linkedin.com";
        user.signingKey = keys.linkedin;
        url."git@github.com-linkedin:".insteadOf = "git@github.com:";
      };
    }
  ];

  # SSH agent key routing — controls which keys 1Password offers per host
  home.file.".config/1Password/ssh/agent.toml".text = ''
    [[ssh-keys]]
    item = "GitHub Personal"

    [[ssh-keys]]
    item = "GitHub Microsoft"

    [[ssh-keys]]
    item = "GitHub LinkedIn"
  '';

  # Public keys on disk so SSH can request the right key from 1Password agent.
  # These are NOT secret — just references for IdentityFile in SSH config.
  home.file.".ssh/1p_personal.pub".text = keys.personal;
  home.file.".ssh/1p_microsoft.pub".text = keys.microsoft;
  home.file.".ssh/1p_linkedin.pub".text = keys.linkedin;

  # Allowed signers for local SSH signature verification (git log --show-signature)
  home.file.".ssh/allowed_signers".text = ''
    m@andreym.com ${keys.personal}
    amoor@microsoft.com ${keys.microsoft}
    amoor@linkedin.com ${keys.linkedin}
  '';

  programs.git.settings.gpg.ssh.allowedSignersFile = "~/.ssh/allowed_signers";
}
