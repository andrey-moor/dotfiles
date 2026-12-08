# An evaluation-only server Mac, built with mkDarwin like a real host. CI
# evaluates it and nobody installs it (flake.nix, `fixtures`).
{
  imports = [
    ../../modules/darwin/default.nix
    ../../modules/darwin/server.nix
  ];

  networking.hostName = "server";
}
