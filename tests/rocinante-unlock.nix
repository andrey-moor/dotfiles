# rocinante's TPM unlock under a software TPM: does the root volume unlock
# with nobody at the keyboard, and does the TPM refuse the key once a volume
# has been unlocked in the same boot?
#
# Modelled on nixpkgs nixos/tests/systemd-initrd-luks-tpm2.nix. What comes
# from the host: hosts/rocinante/unlock.nix (the TPM in the initrd, no
# emergency shell, the enroll command with its PCR 7 and PCR 15 policy) and
# the crypttab options of the host's cryptroot, read from the evaluated
# nixosConfigurations.rocinante. The VM test framework replaces every LUKS
# device with its own, so the options are copied from there, not imported.
#
# Not covered here: Secure Boot and lanzaboote (the VM boots plain
# systemd-boot, so PCR 7 holds the "Secure Boot off" value), the measuring
# stub (systemd.tpm2_measured_os=1 stands in for it, as in the nixpkgs test),
# the disko layout, and the machine's firmware TPM.
#
# `nix build .#checks.x86_64-linux.rocinante-unlock -L` runs it. It needs
# x86_64 Linux with KVM. CI runs it when the unlock files change and weekly
# (.github/workflows/unlock.yaml).
{ hostConfig }:

{ lib, ... }:

let
  hostRoot = hostConfig.boot.initrd.luks.devices.cryptroot;
in
{
  name = "rocinante-unlock";

  nodes.machine =
    { pkgs, ... }:
    {
      virtualisation = {
        # vdb is the root volume, vdc the probe volume.
        emptyDiskImages = [
          512
          512
        ];
        useBootLoader = true;
        # Booting off the TPM2-encrypted device requires an available init script
        mountHostNixStore = true;
        efi.OVMF = pkgs.OVMFFull; # only OVMFFull contains TCG
        useEFIBoot = true;
        tpm.enable = true;
      };
      boot.loader.systemd-boot.enable = true;

      environment.systemPackages = [ pkgs.cryptsetup ];

      specialisation.boot-luks.configuration = {
        imports = [ ../hosts/rocinante/unlock.nix ];

        boot.initrd.luks.devices = lib.mkVMOverride {
          cryptroot = {
            device = "/dev/vdb";
            inherit (hostRoot) crypttabExtraOpts allowDiscards;
          };
        };
        # The volume key is measured only when the OS is marked as measured
        # or booted through a measuring stub. On the machine lanzaboote's stub
        # does that.
        boot.kernelParams = [ "systemd.tpm2_measured_os=1" ];

        virtualisation.rootDevice = "/dev/mapper/cryptroot";
      };

      system.stateVersion = "27.05";
    };

  testScript =
    { nodes, ... }:
    let
      boot-luks = nodes.machine.specialisation.boot-luks.configuration;
      toplevel = boot-luks.system.build.toplevel;
      enroll = "${boot-luks.system.build.luksTpm2Enroll}/bin/luks-tpm2-enroll";
      attachProbe = "systemd-cryptsetup attach probe /dev/vdc - tpm2-device=auto,headless=true";
    in
    ''
      machine.wait_for_unit("multi-user.target")

      with subtest("enroll the root and a probe volume with the host's command"):
          machine.succeed("echo -n supersecret | cryptsetup luksFormat -q --iter-time=1 /dev/vdb -")
          machine.succeed("echo -n supersecret | cryptsetup luksOpen -q /dev/vdb cryptroot")
          machine.succeed("mkfs.ext4 /dev/mapper/cryptroot")
          machine.succeed("PASSWORD=supersecret ${enroll} /dev/vdb")
          machine.succeed("echo -n probepass | cryptsetup luksFormat -q --iter-time=1 /dev/vdc -")
          machine.succeed("PASSWORD=probepass ${enroll} /dev/vdc")

      with subtest("no volume unlocked yet, so the TPM releases the probe key"):
          machine.succeed("${attachProbe}")
          machine.succeed("systemd-cryptsetup detach probe")

      with subtest("the root volume unlocks at boot without a passphrase"):
          machine.succeed("${toplevel}/bin/switch-to-configuration boot")
          machine.succeed("sync")
          machine.crash()
          machine.wait_for_unit("multi-user.target")
          assert "/dev/mapper/cryptroot on / type ext4" in machine.succeed("mount")

      # Proves the host's tpm2-measure-pcr=yes reached the initrd.
      with subtest("the unlock measured the volume key into PCR 15"):
          machine.succeed("grep -q volume-key /run/log/systemd/tpm2-measure.log")
          pcr = machine.succeed("tpm2_pcrread sha256:15")
          assert "15: 0x${lib.concatStrings (lib.genList (_: "0") 64)}" not in pcr, pcr

      with subtest("after that unlock the TPM refuses the probe key"):
          machine.fail("${attachProbe}")
    '';
}
