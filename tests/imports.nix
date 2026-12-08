# Fails when a .nix file under home/ or modules/ is imported by no host.
# `nix flake check` runs it as checks.<system>.imports.
#
# The evaluation-only hosts in tests/hosts (flake.nix, `fixtures`) count as
# hosts. They keep a module honest that no real host imports yet.
#
# "Imported" is read from the module system itself: every configuration's
# `graph` lists each module file it loaded, through every level of imports.
# A home-manager user inside a nix-darwin or NixOS host is a submodule with a
# graph of its own, so that submodule is evaluated again here to read it.
{
  lib,
  self,
  user,
  fixtures,
}:
let
  root = toString self;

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
  # home-manager's `users` option evaluates it. This reads home-manager
  # internals: the submodule type of `home-manager.users` (its
  # nestedTypes.elemType.functor.payload with modules, specialArgs and class)
  # and the option's definitionsWithLocations. If home-manager renames or
  # moves any of them, the check fails with an evaluation error. If it loads
  # user modules some other way, those files show up as imported by no host.
  # Neither case is a silent pass.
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

  systems =
    lib.attrValues (self.darwinConfigurations or { } // self.nixosConfigurations or { }) ++ fixtures;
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
  orphans = lib.filter (file: !isLoaded file) files;
in
if orphans != [ ] then
  throw "FAIL imported by no host: ${lib.concatStringsSep ", " orphans}"
else
  "ok ${toString (lib.length files)} files under home/ and modules/ are imported"
