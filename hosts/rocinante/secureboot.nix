# hosts/rocinante/secureboot.nix -- Secure Boot with the machine's own keys
#
# lanzaboote replaces systemd-boot. It signs systemd-boot and one kernel and
# initrd image per generation. The keys are made on the machine, not stored in
# the repo:
#
#   1. The install writes unsigned images (allowUnsigned follows
#      autoGenerateKeys).
#   2. On the first boot generate-sb-keys runs `sbctl create-keys` into
#      pkiBundle. prepare-sb-auto-enroll then puts the signed key variables
#      on the ESP, signs everything on the ESP, and reboots.
#   3. On that boot systemd-boot enrolls the keys, but only when the firmware
#      is in Setup Mode. Clearing the factory keys in the firmware menu is the
#      one step that needs a person (hosts/rocinante/README.md, the visit).
#
# The signing key lives on the encrypted root. Anyone with root on the
# running system can sign a boot chain.
#
# Hibernation is off (./common.nix). lanzaboote issue 628 reports that it
# breaks the TPM policy update.

{ pkgs, inputs, ... }:

{
  imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

  # systemd-boot stays off (its default): lanzaboote installs and signs it.
  boot.loader.efi.canTouchEfiVariables = true;

  boot.lanzaboote = {
    enable = true;
    # Where sbctl keeps the keys.
    pkiBundle = "/var/lib/sbctl";
    # No kernel command line editing at the boot menu. It defaults to on,
    # and anyone at the keyboard could add init=/bin/sh.
    settings.editor = false;
    autoGenerateKeys.enable = true;
    autoEnrollKeys = {
      enable = true;
      autoReboot = true;
      # Microsoft's keys stay enrolled next to ours (the default, said here).
      # Option ROMs and firmware tools signed by Microsoft keep loading.
      includeMicrosoftKeys = true;
      # The lanzaboote guide names Framework machines: their firmware
      # updates need the vendor's built-in certificates.
      includeFirmwareBuiltinKeys = true;
    };
  };

  environment.systemPackages = [ pkgs.sbctl ];
}
