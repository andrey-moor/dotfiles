# home/linux.nix -- home-manager modules for the non-NixOS Linux host
#
# Only rocinante imports it, while it runs Arch. intune.nix is the Arch-era
# portal and broker stack (x86_64 .debs). A NixOS host should import
# linux/{firefox,wayvnc}.nix directly instead of this bundle.
# Host-specific: edge.nix (rocinante, x86_64).

{
  imports = [
    ./linux/firefox.nix
    ./linux/intune.nix
    ./linux/wayvnc.nix
  ];
}
