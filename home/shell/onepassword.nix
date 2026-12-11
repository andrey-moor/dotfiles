# home/shell/onepassword.nix -- 1Password SSH agent integration
# Uses 1Password for SSH auth and git commit signing instead of gpg-agent/YubiKey
#
# The public key is written once, below. Every use in this file reads it from
# there: commit signing, the key stub for ssh and the allowed signers.

{
  pkgs,
  ...
}:

let
  # Public key of the 1Password item "GitHub Personal". Not secret.
  keys = {
    personal = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICdtwwW6A7j8vesJzYxp06VugC0Go+q1rBCbTXbCzSfs";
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

  # SSH agent key routing — controls which keys 1Password offers per host
  home.file.".config/1Password/ssh/agent.toml".text = ''
    [[ssh-keys]]
    item = "GitHub Personal"
  '';

  # Public keys on disk so SSH can request the right key from 1Password agent.
  # These are NOT secret — just references for IdentityFile in SSH config.
  home.file.".ssh/1p_personal.pub".text = keys.personal;

  # Allowed signers for local SSH signature verification (git log --show-signature)
  home.file.".ssh/allowed_signers".text = ''
    m@andreym.com ${keys.personal}
  '';

  programs.git.settings.gpg.ssh.allowedSignersFile = "~/.ssh/allowed_signers";
}
