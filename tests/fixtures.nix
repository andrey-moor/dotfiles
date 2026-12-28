# Fails when a new workstation Mac or a server Mac would not be cheap to add.
# `nix flake check` runs it as checks.<system>.fixtures.
#
# The fixtures are the evaluation-only Macs in tests/hosts (flake.nix,
# `fixtures`). Each one's system derivation is instantiated, not built, so a
# fixture that does not evaluate fails here. Then:
#   * the server has no casks, and no openvpn or YubiKey tools at home
#   * the workstation has behemoth's casks, minus the ones behemoth's host
#     roles (containers.nix, yubikey-share.nix) and its host file add
#   * the VM test Mac runs as admin and has the workstation's casks minus
#     at least one, and none that the workstation lacks
{
  lib,
  self,
  fixtures,
}:
let
  root = toString self;
  behemoth = self.darwinConfigurations.behemoth;

  casks = configuration: map (cask: cask.name) configuration.config.homebrew.casks;

  homePackages =
    configuration:
    let
      inherit (configuration) config;
    in
    map lib.getName config.home-manager.users.${config.system.primaryUser}.home.packages;

  # The casks a host role module or behemoth's own host file declares, read
  # from where each definition comes from.
  roleFiles =
    map (file: "${root}/modules/darwin/${file}") [
      "containers.nix"
      "yubikey-share.nix"
    ]
    # flake.nix imports the host as a directory, so that is the recorded file.
    ++ [ "${root}/hosts/behemoth" ];
  roleDefinitions = behemoth.options.homebrew.casks.definitionsWithLocations;
  roleCasks = lib.concatMap (
    def: lib.optionals (lib.elem def.file roleFiles) def.value
  ) roleDefinitions;

  notOnServer = [
    "openvpn"
    "yubikey-manager"
    "yubikey-personalization"
  ];
  serverExtras = lib.intersectLists notOnServer (homePackages fixtures.server);

  workstationCasks = lib.sort lib.lessThan (casks fixtures.newmac);
  behemothShared = lib.sort lib.lessThan (lib.subtractLists roleCasks (casks behemoth));

  vmCasks = casks fixtures.vm-test;
  vmExtra = lib.subtractLists workstationCasks vmCasks;
  vmUser = fixtures.vm-test.config.system.primaryUser;

  failures =
    lib.optional (
      casks fixtures.server != [ ]
    ) "the server fixture has casks: ${toString (casks fixtures.server)}"
    ++ lib.optional (
      serverExtras != [ ]
    ) "the server fixture's home packages include ${toString serverExtras}"
    ++ lib.optional (roleCasks == [ ]) "no cask in behemoth comes from a host role, check roleFiles"
    ++ lib.optional (workstationCasks != behemothShared) (
      "the workstation fixture's casks differ from behemoth's without its host roles."
      + " Only in the fixture: ${toString (lib.subtractLists behemothShared workstationCasks)}."
      + " Only in behemoth: ${toString (lib.subtractLists workstationCasks behemothShared)}."
    )
    ++ lib.optional (vmUser != "admin") "the vm-test fixture runs as ${vmUser}, not admin"
    ++ lib.optional (
      vmExtra != [ ]
    ) "the vm-test fixture has casks the workstation lacks: ${toString vmExtra}"
    ++ lib.optional (
      lib.length vmCasks >= lib.length workstationCasks
    ) "the vm-test fixture excludes no cask";

  # Instantiating the derivation is what proves the fixture evaluates.
  evaluated = lib.mapAttrsToList (
    name: configuration:
    builtins.seq (builtins.unsafeDiscardStringContext configuration.config.system.build.toplevel.drvPath) name
  ) fixtures;
in
if failures != [ ] then
  throw "FAIL ${lib.concatStringsSep "; " failures}"
else
  "ok ${lib.concatStringsSep " and " evaluated} evaluate, ${toString (lib.length roleCasks)} casks come from behemoth's host roles"
