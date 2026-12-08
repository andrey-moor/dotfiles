# home/core.nix -- home-manager modules every workstation gets
#
# The headless base plus the terminal configs, GPG with the YubiKey tools,
# the 1Password SSH keys with commit signing, and the VPN client.

{
  imports = [
    ./base.nix

    ./shell/alacritty.nix
    ./shell/ghostty.nix
    ./shell/gpg.nix
    ./shell/onepassword.nix
    ./shell/openvpn.nix
  ];
}
