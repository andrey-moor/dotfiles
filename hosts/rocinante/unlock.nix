# hosts/rocinante/unlock.nix -- the TPM unlocks the root volume at boot
#
# Nobody sits at this machine, so a restart must not wait for a passphrase.
# The policy has four parts:
#
#   1. Secure Boot with the machine's own keys (./secureboot.nix). The
#      firmware measures the Secure Boot state and the certificate that
#      verified the boot loader into PCR 7. Another boot loader, another key
#      set or Secure Boot switched off all change PCR 7.
#   2. tpm2-measure-pcr=yes below. systemd measures the volume key into
#      PCR 15 when it unlocks the volume.
#   3. The TPM slot is bound to PCR 7 and to PCR 15 at all zeros. The key is
#      released only while no volume has been unlocked in this boot.
#   4. cryptroot-measured below stops the boot when PCR 15 still reads all
#      zeros after the unlock.
#
# Parts 2 to 4 stop the attack where someone swaps the encrypted partition
# for one of their own, lets the initrd fall back to its passphrase, and then
# asks the TPM for the real key from their own root filesystem. Unlocking the
# fake volume changes PCR 15, so the TPM refuses. This only holds while the
# root volume is the first one unlocked with tpm2-measure-pcr in a boot.
#
# Why part 4 exists. systemd-cryptsetup activates the volume first and
# measures afterwards, and it ignores a failed measurement
# (src/cryptsetup/cryptsetup.c, measured_crypt_activate_by_volume_key, "OK
# if fails"). It also skips the measurement when efi_measured_os() is false
# (src/shared/efi-loader.c). Without a kernel parameter that function asks
# an EFI variable the boot stub sets. systemd.tpm2_measured_os=1 below
# answers it in the signed kernel command line instead, and part 4 catches
# every other way the measurement can go missing.
#
# The enrollment itself is a command, not configuration: `sudo
# luks-tpm2-enroll` replaces the TPM slot with one bound to this policy
# (hosts/rocinante/README.md). tests/rocinante-unlock.nix imports this file
# and runs the same command under a software TPM.
#
# The passphrase slot stays as the recovery path. A passphrase unlock is
# measured too, so it passes part 4.

{ lib, pkgs, ... }:

let
  zero = builtins.concatStringsSep "" (builtins.genList (_: "0") 64);

  # The digest systemd measures into PCR 15 for the root volume:
  # HMAC-SHA256 keyed with the volume key over "cryptsetup:cryptroot:<LUKS
  # UUID>" (src/shared/cryptsetup-util.c, cryptsetup_get_volume_key_id). With
  # a value here, systemd-cryptsetup refuses any volume whose key gives
  # another digest (fixate-volume-key= in man/crypttab.xml), so a swapped
  # partition does not even unlock. It is known only after the install:
  # README, Phase 3, fills it in from `sudo luks-volume-key-digest`. While it
  # is null the option is left out.
  volumeKeyDigest = null;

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

  # Prints the value for volumeKeyDigest: the sha256 digest of this boot's
  # volume key measurement for cryptroot. The log is JSON records, each
  # preceded by an RS character (src/shared/tpm2-util.c).
  keyDigest = pkgs.writeShellApplication {
    name = "luks-volume-key-digest";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
    ];
    text = ''
      tr -d '\036' < /run/log/systemd/tpm2-measure.log | jq -r '
        select(.content.eventType == "volume-key")
        | select(.content.string | startswith("cryptsetup:cryptroot:"))
        | .digests[] | select(.hashAlg == "sha256") | .digest'
    '';
  };
in
{
  boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = [
    "tpm2-device=auto"
    "tpm2-measure-pcr=yes"
  ]
  ++ lib.optional (volumeKeyDigest != null) "fixate-volume-key=${volumeKeyDigest}";

  # Measure even when the stub did not leave its EFI variable. The command
  # line is part of the signed image, and the boot menu editor is off
  # (./secureboot.nix), so nobody can drop this at boot.
  boot.kernelParams = [ "systemd.tpm2_measured_os=1" ];

  # Part 4. Runs after the root volume is unlocked and before it is mounted.
  # It fails when PCR 15 is all zeros or cannot be read. sysroot.mount
  # requires it, so the boot stops in the initrd, and with emergencyAccess
  # off there is no shell. A TPM that is gone entirely therefore also stops
  # the boot, even with the passphrase (README, "If the TPM fails").
  boot.initrd.systemd.services.cryptroot-measured = {
    description = "Require the root volume key in PCR 15";
    unitConfig.DefaultDependencies = false;
    requires = [ "systemd-cryptsetup@cryptroot.service" ];
    after = [
      "systemd-cryptsetup@cryptroot.service"
      "tpm2.target"
    ];
    before = [ "sysroot.mount" ];
    requiredBy = [ "sysroot.mount" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StandardOutput = "journal+console";
      StandardError = "journal+console";
    };
    # The kernel exposes each PCR of the sha256 bank as a hex string.
    script = ''
      if ! pcr=$(cat /sys/class/tpm/tpm0/pcr-sha256/15); then
        echo "cryptroot-measured: cannot read PCR 15, refusing to boot"
        exit 1
      fi
      if [ "$pcr" = "${zero}" ]; then
        echo "cryptroot-measured: PCR 15 is all zeros after the unlock, refusing to boot"
        exit 1
      fi
      echo "cryptroot-measured: PCR 15 holds a measurement"
    '';
  };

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
    keyDigest
    pkgs.tpm2-tools # tpm2_pcrread, for the checks in the README
  ];

  # The VM test runs the command before this configuration is booted.
  system.build.luksTpm2Enroll = enroll;
}
