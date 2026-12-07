# Fails when a nix-darwin or NixOS host's networking.hostName differs from its
# name in flake.nix. `just switch` and darwin-rebuild pick the configuration by
# host name, so the two must agree. `nix flake check` runs it as
# checks.<system>.hostnames.
{ lib, self }:
let
  hosts = self.darwinConfigurations or { } // self.nixosConfigurations or { };
  check =
    name: configuration:
    let
      inherit (configuration.config.networking) hostName;
    in
    if hostName == name then
      "ok ${name}"
    else
      # toJSON prints a missing hostName as null instead of failing to coerce it.
      throw "FAIL host ${name} sets networking.hostName = ${builtins.toJSON hostName}";
in
lib.concatStringsSep "\n" (lib.mapAttrsToList check hosts)
