# Fails when a .nix file under home/ or modules/ is imported by no host.
# `nix flake check` runs it as checks.<system>.imports.
#
# "Imported" is read from the module system itself: every configuration's
# `graph` lists each module file it loaded, through every level of imports.
# A home-manager user inside a nix-darwin or NixOS host is a submodule with a
# graph of its own, so that submodule is evaluated again here to read it.
{
  lib,
  self,
  user,
}:
let
  root = toString self;

  # The desktop layer has no host while rocinante is still Arch. Delete this
  # list when rocinante's NixOS configuration lands and imports it.
  allowed = [
    "modules/nixos/"
    "home/linux/desktop.nix"
    "home/linux/desktop/"
    "home/linux/theme.nix"
  ];

  files =
    let
      walk =
        dir:
        lib.concatLists (
          lib.mapAttrsToList (
            name: type:
            if type == "directory" then
              walk "${dir}/${name}"
            else if lib.hasSuffix ".nix" name then
              [ "${dir}/${name}" ]
            else
              [ ]
          ) (builtins.readDir "${root}/${dir}")
        );
    in
    walk "home" ++ walk "modules";

  graphFiles = graph: lib.concatMap (node: [ (toString node.file) ] ++ graphFiles node.imports) graph;

  # The home-manager user of a nix-darwin or NixOS host, evaluated the way
  # home-manager's `users` option evaluates it.
  hmGraph =
    configuration:
    let
      option = configuration.options.home-manager.users;
      inherit (option.type.nestedTypes.elemType.functor.payload) modules specialArgs class;
      userModules = lib.concatMap (
        def:
        lib.optional (def.value ? ${user}) {
          _file = def.file;
          imports = [ def.value.${user} ];
        }
      ) option.definitionsWithLocations;
    in
    (lib.evalModules {
      inherit specialArgs class;
      modules = modules ++ [ { _module.args.name = user; } ] ++ userModules;
    }).graph;

  systems = lib.attrValues (self.darwinConfigurations or { } // self.nixosConfigurations or { });
  homes = lib.attrValues (self.homeConfigurations or { });

  loaded = lib.unique (
    lib.concatMap (c: graphFiles c.graph ++ graphFiles (hmGraph c)) systems
    ++ lib.concatMap (c: graphFiles c.graph) homes
  );

  # A directory import such as `./home` loads its default.nix.
  isLoaded =
    file:
    lib.elem "${root}/${file}" loaded
    || (lib.hasSuffix "/default.nix" file && lib.elem "${root}/${dirOf file}" loaded);
  isAllowed = file: lib.any (prefix: lib.hasPrefix prefix file) allowed;
  orphans = lib.filter (file: !isLoaded file && !isAllowed file) files;
in
if orphans == [ ] then
  "ok ${toString (lib.length files)} files under home/ and modules/ are imported or allowed"
else
  throw "FAIL imported by no host: ${lib.concatStringsSep ", " orphans}"
