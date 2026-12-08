# home/base.nix -- home-manager modules every host gets, a headless server too
#
# No GUI terminal config, no YubiKey or GPG tooling, no 1Password keys or
# commit signing, no VPN client. home/core.nix adds those for workstations.

{
  imports = [
    ./profiles/andreym.nix

    ./shell/atuin.nix
    ./shell/bat.nix
    ./shell/direnv.nix
    ./shell/git.nix
    ./shell/lazygit.nix
    ./shell/nushell.nix
    ./shell/ssh.nix
    ./shell/starship.nix
    ./shell/tmux.nix
  ];
}
