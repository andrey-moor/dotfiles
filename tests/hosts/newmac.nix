# An evaluation-only workstation Mac, built with mkDarwin like a real host. CI
# evaluates it and nobody installs it (flake.nix, `fixtures`).
{
  imports = [
    ../../modules/darwin/default.nix
    ../../modules/darwin/workstation.nix
  ];

  networking.hostName = "newmac";
}
