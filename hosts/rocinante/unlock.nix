# hosts/rocinante/unlock.nix -- the TPM unlocks the root volume at boot
#
# Nobody sits at this machine, so a restart must not wait for a passphrase.
# The policy has three parts:
#
#   1. Secure Boot with the machine's own keys (./secureboot.nix). The
#      firmware measures the Secure Boot state and the certificate that
#      verified the boot loader into PCR 7. Another boot loader, another key
#      set or Secure Boot switched off all change PCR 7.
#   2. tpm2-measure-pcr=yes below. systemd measures the volume key into
#      PCR 15 when it unlocks the volume.
#   3. The TPM slot is bound to PCR 7 and to PCR 15 at all zeros. The key is
#      released only while no volume has been unlocked in this boot.
#
# Parts 2 and 3 stop the attack where someone swaps the encrypted partition
# for one of their own, lets the initrd fall back to its passphrase, and then
# asks the TPM for the real key from their own root filesystem. Unlocking the
# fake volume changes PCR 15, so the TPM refuses. This only holds while the
# root volume is the first one unlocked with tpm2-measure-pcr in a boot.
#
# The enrollment itself is a command, not configuration: `sudo
# luks-tpm2-enroll` replaces the TPM slot with one bound to this policy
# (hosts/rocinante/README.md). tests/rocinante-unlock.nix runs the same
# command and the same crypttab options under a software TPM.
#
# The passphrase slot stays as the recovery path.

{ pkgs, ... }:

let
  zero = builtins.concatStringsSep "" (builtins.genList (_: "0") 64);

  # The root partition by GPT label (./disko.nix), so the command does not
  # depend on which disk the kernel calls nvme0n1.
  enroll = pkgs.writeShellApplication {
    name = "luks-tpm2-enroll";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      device=''${1:-/dev/disk/by-partlabel/disk-main-luks}
      # Asks for an existing passphrase unless PASSWORD is set.
      systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto \
        --tpm2-pcrs='7+15:sha256=${zero}' "$device"
    '';
  };
in
{
  boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = [
    "tpm2-device=auto"
    "tpm2-measure-pcr=yes"
  ];

  # The default already, said here because the unlock needs it: the TPM
  # driver and systemd's TPM units in the initrd.
  boot.initrd.systemd.tpm2.enable = true;

  # A failed boot must not hand out a root shell. Someone at the keyboard
  # gets the passphrase prompt and nothing else.
  boot.initrd.systemd.emergencyAccess = false;

  # The TPM device permissions and the tss group.
  security.tpm2.enable = true;

  environment.systemPackages = [
    enroll
    pkgs.tpm2-tools # tpm2_pcrread, for the checks in the README
  ];

  # The VM test runs the command before this configuration is booted.
  system.build.luksTpm2Enroll = enroll;
}
