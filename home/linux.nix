# home/linux.nix -- home-manager modules for the non-NixOS Linux host
#
# Only rocinante imports it, while it runs Arch. The NixOS host imports
# linux/{firefox,wayvnc}.nix directly, next to its desktop modules.

{
  imports = [
    ./linux/firefox.nix
    ./linux/wayvnc.nix
  ];
}
