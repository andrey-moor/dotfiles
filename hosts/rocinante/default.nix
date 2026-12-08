# hosts/rocinante/default.nix -- rocinante as NixOS (nixosConfigurations.rocinante)
#
# Framework Desktop, x86_64, two NVMe disks, no monitor. A personal dev box
# reached over ssh and a VNC desktop from the Mac. hosts/rocinante/README.md
# has the install runbook.
#
# Until the re-image, the machine still runs Arch with standalone
# home-manager: ./arch.nix, homeConfigurations.rocinante. On re-image day
# that file and its flake block are deleted.
#
#   ./common.nix      the system the VM test boots too
#   ./hardware.nix    nixos-hardware profile, firmware, initrd drivers, network
#   ./disko.nix       one disk: ESP, LUKS2, btrfs
#   ./secureboot.nix  lanzaboote with keys made on the machine
#   ./unlock.nix      TPM2 unlock bound to PCR 7 and PCR 15

{
  config,
  lib,
  user,
  ...
}:

let
  # false until secrets/rocinante.yaml exists. That file holds the user's
  # password hash, made on install day (README, "Secrets"). While false the
  # user has no password: ssh with a key works, sudo and the lock screen do
  # not. Flip it to true in the same commit that adds the file. Evaluation
  # and the CI build work in both states. A missing file with true fails
  # evaluation, which is the point.
  hasPasswordSecret = false;
in
{
  imports = [
    ./hardware.nix
    ./disko.nix
    ./secureboot.nix
    ./unlock.nix
    ./common.nix
  ];

  networking.hostName = "rocinante";

  sops = {
    # The recipient is derived from this machine's ssh host key (ssh-to-age),
    # so no age key is ever copied in. The host key is kept in 1Password and
    # placed by the install (README).
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
    defaultSopsFile = ../../secrets/wayvnc.yaml;
    secrets = lib.mkMerge [
      { "wayvnc-rocinante".owner = user; }
      (lib.mkIf hasPasswordSecret {
        # A yescrypt hash from `mkpasswd`, decrypted before the users are
        # created.
        password = {
          sopsFile = ../../secrets/rocinante.yaml;
          neededForUsers = true;
        };
      })
    ];
  };

  # The password comes from sops alone. A `passwd` on the machine would be
  # undone at the next switch.
  users.mutableUsers = false;
  users.users.${user}.hashedPasswordFile =
    lib.mkIf hasPasswordSecret config.sops.secrets.password.path;

  warnings =
    lib.optional (!hasPasswordSecret)
      "rocinante has no login password yet: create secrets/rocinante.yaml and set hasPasswordSecret in hosts/rocinante/default.nix (README, Secrets).";

  # system.autoUpgrade (modules/nixos/base.nix) adds a generation a day.
  # Old generations go after 30 days, and lanzaboote keeps 10 on the ESP
  # (./secureboot.nix). persistent catches up after a missed run.
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
    persistent = true;
  };

  home-manager.users.${user}.modules.linux.wayvnc.passwordFile =
    config.sops.secrets."wayvnc-rocinante".path;

  # The nixpkgs release of the install. Never change it afterwards.
  system.stateVersion = "27.05";
}
