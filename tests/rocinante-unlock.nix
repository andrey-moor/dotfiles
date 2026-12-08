# rocinante's TPM unlock under a software TPM: does the root volume unlock
# with nobody at the keyboard, does the TPM refuse the key once a volume has
# been unlocked in the same boot, and does a boot stop when the unlock was
# not measured?
#
# Modelled on nixpkgs nixos/tests/systemd-initrd-luks-tpm2.nix. What comes
# from the host: hosts/rocinante/unlock.nix (the TPM in the initrd, no
# emergency shell, systemd.tpm2_measured_os=1, the cryptroot-measured check,
# the enroll and digest commands) and the crypttab options of the host's
# cryptroot, read from the evaluated nixosConfigurations.rocinante. The VM
# test framework replaces every LUKS device with its own, so the options are
# copied from there, not imported. fixate-volume-key is left out of the copy:
# the host's value belongs to the real disk. The subtests below check that
# option on their own.
#
# Disks: vdb is the root volume, vdc the probe volume, vdd a foreign volume
# with its own passphrase and no TPM slot. Three boot entries use them:
# boot-luks (root on vdb), foreign (vdd in the root's place, as if someone
# swapped the partition) and unmeasured (root on vdb with the measurement
# switched off, as if the stub had not marked the OS as measured).
#
# Not covered here: Secure Boot and lanzaboote (the VM boots plain
# systemd-boot, so PCR 7 holds the "Secure Boot off" value), the disko layout
# and its partition labels, and the machine's firmware TPM.
#
# `nix build .#checks.x86_64-linux.rocinante-unlock -L` runs it. It needs
# x86_64 Linux with KVM. CI runs it on every pull request
# (.github/workflows/unlock.yaml).
{ hostConfig }:

{ lib, ... }:

let
  hostRoot = hostConfig.boot.initrd.luks.devices.cryptroot;
  zero = lib.concatStrings (lib.genList (_: "0") 64);

  # Root on `device`, unlocked with the host's options.
  luksRoot = device: {
    imports = [ ../hosts/rocinante/unlock.nix ];

    boot.initrd.luks.devices = lib.mkVMOverride {
      cryptroot = {
        inherit device;
        inherit (hostRoot) allowDiscards;
        crypttabExtraOpts = builtins.filter (
          o: !lib.hasPrefix "fixate-volume-key=" o
        ) hostRoot.crypttabExtraOpts;
      };
    };

    virtualisation.rootDevice = "/dev/mapper/cryptroot";
  };
in
{
  name = "rocinante-unlock";

  # A boot that waits for a line that never comes must not hold CI for an hour.
  globalTimeout = 1200;

  nodes.machine =
    { pkgs, ... }:
    {
      virtualisation = {
        emptyDiskImages = [
          512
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

      specialisation.boot-luks.configuration = luksRoot "/dev/vdb";
      specialisation.foreign.configuration = luksRoot "/dev/vdd";
      # The last systemd.tpm2_measured_os on the command line wins
      # (src/basic/proc-cmdline.c, cmdline_get_key).
      specialisation.unmeasured.configuration = {
        imports = [ (luksRoot "/dev/vdb") ];
        boot.kernelParams = lib.mkAfter [ "systemd.tpm2_measured_os=0" ];
        # The test framework panics the VM when the initrd reaches
        # emergency.target. The host does not, so this boot shows what the
        # host does there.
        boot.initrd.systemd.services.panic-on-fail.enable = false;
      };
      # The positive control for the shell probe below. Same failed boot,
      # but with the emergency shell the host turns off.
      specialisation.unmeasured-open.configuration = {
        imports = [ (luksRoot "/dev/vdb") ];
        boot.kernelParams = lib.mkAfter [ "systemd.tpm2_measured_os=0" ];
        boot.initrd.systemd.services.panic-on-fail.enable = false;
        boot.initrd.systemd.emergencyAccess = lib.mkForce true;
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
      attachRoot = "systemd-cryptsetup attach realroot /dev/vdb - tpm2-device=auto,headless=true";
      debugLog = "SYSTEMD_LOG_LEVEL=debug SYSTEMD_LOG_TARGET=console";
    in
    ''
      import hashlib
      import hmac
      import json
      import time

      zero = "${zero}"
      policy_mismatch = "Current policy digest does not match stored policy digest"


      def pcr15():
          return machine.succeed("tpm2_pcrread sha256:15")


      def volume_key_digest(device, key_file, name):
          # What systemd measures and what fixate-volume-key compares:
          # HMAC-SHA256 keyed with the volume key over cryptsetup:<name>:<uuid>.
          machine.succeed(
              f"cryptsetup luksDump -q --dump-volume-key --volume-key-file /tmp/vk --key-file {key_file} {device}"
          )
          key = bytes.fromhex(machine.succeed("basenc --base16 -w0 /tmp/vk").strip())
          machine.succeed("rm /tmp/vk")
          uuid = machine.succeed(f"cryptsetup luksUUID {device}").strip()
          return hmac.new(key, f"cryptsetup:{name}:{uuid}".encode(), hashlib.sha256).hexdigest()


      def boot_once(title):
          entries = json.loads(machine.succeed("bootctl list --json=short"))
          ids = [e["id"] for e in entries if title in e.get("showTitle", e.get("title", ""))]
          assert len(ids) == 1, entries
          machine.succeed(f"bootctl set-oneshot {ids[0]}")
          machine.succeed("sync")
          machine.crash()
          machine.start()


      refused = "PCR 15 is all zeros after the unlock, refusing to boot"


      def shell_answers():
          # Type a command on the keyboard and on the serial line. A shell
          # runs it and the kernel log, which reaches the serial console,
          # shows the sum. The typed text holds no "42", so an echo of the
          # typing cannot match.
          probe = "echo shell-probe-$((40+2)) > /dev/kmsg\n"
          time.sleep(5)
          for _ in range(3):
              machine.send_chars("\n" + probe)
              machine.send_console("\n" + probe)
              try:
                  machine.wait_for_console_text("shell-probe-42", timeout=20)
                  return True
              except Exception:
                  pass
          return False


      def refused_on_policy(command):
          status, out = machine.execute(f"${debugLog} {command} 2>&1")
          print(out)
          assert status != 0, "the TPM released the key"
          assert policy_mismatch in out, "failed for another reason than the PCR policy"


      machine.wait_for_unit("multi-user.target")

      with subtest("enroll the root and a probe volume with the host's command"):
          machine.succeed("echo -n supersecret | cryptsetup luksFormat -q --iter-time=1 /dev/vdb -")
          machine.succeed("echo -n supersecret | cryptsetup luksOpen -q /dev/vdb cryptroot")
          machine.succeed("mkfs.ext4 /dev/mapper/cryptroot")
          machine.succeed("PASSWORD=supersecret ${enroll} /dev/vdb")
          machine.succeed("echo -n probepass | cryptsetup luksFormat -q --iter-time=1 /dev/vdc -")
          machine.succeed("PASSWORD=probepass ${enroll} /dev/vdc")

      with subtest("make a foreign volume with its own passphrase and no TPM slot"):
          machine.succeed("echo -n foreignpass | cryptsetup luksFormat -q --iter-time=1 /dev/vdd -")
          machine.succeed("echo -n foreignpass | cryptsetup luksOpen -q /dev/vdd foreign")
          machine.succeed("mkfs.ext4 /dev/mapper/foreign")
          machine.succeed("mkdir -p /mnt && mount /dev/mapper/foreign /mnt && touch /mnt/foreign-root && umount /mnt")
          machine.succeed("cryptsetup close foreign")

      with subtest("the enrolled TPM slot is bound to PCR 7 and PCR 15 in the sha256 bank"):
          meta = json.loads(machine.succeed("cryptsetup luksDump --dump-json-metadata /dev/vdb"))
          tokens = [t for t in meta["tokens"].values() if t["type"] == "systemd-tpm2"]
          print(tokens)
          assert len(tokens) == 1, tokens
          assert tokens[0]["tpm2-pcrs"] == [7, 15], tokens[0]["tpm2-pcrs"]
          assert tokens[0].get("tpm2-pcr-bank") == "sha256", tokens[0]

      with subtest("no volume unlocked yet, so the TPM releases the probe key"):
          machine.succeed("${attachProbe}")
          machine.succeed("systemd-cryptsetup detach probe")

      with subtest("the root volume unlocks at boot without a passphrase"):
          machine.succeed("${toplevel}/bin/switch-to-configuration boot")
          machine.succeed("sync")
          machine.crash()
          machine.wait_for_unit("multi-user.target")
          assert "/dev/mapper/cryptroot on / type ext4" in machine.succeed("mount")

      # Proves the host's tpm2-measure-pcr=yes and kernel parameter reached
      # the initrd, and that the initrd check ran and passed.
      with subtest("the unlock measured the volume key into PCR 15 and the initrd checked it"):
          machine.succeed("grep -q volume-key /run/log/systemd/tpm2-measure.log")
          pcr = pcr15()
          assert f"15: 0x{zero}" not in pcr, pcr
          machine.succeed("journalctl -b -o cat | grep -q 'cryptroot-measured: PCR 15 holds a measurement'")

      with subtest("after that unlock the TPM refuses the probe key on the PCR policy"):
          refused_on_policy("${attachProbe}")

      with subtest("luks-volume-key-digest prints the root's fixate-volume-key value"):
          machine.succeed("echo -n supersecret > /tmp/root.key")
          expected = volume_key_digest("/dev/vdb", "/tmp/root.key", "cryptroot")
          printed = machine.succeed("luks-volume-key-digest").strip()
          print("printed", printed, "expected", expected)
          assert printed == expected, (printed, expected)

      with subtest("fixate-volume-key refuses another key and accepts the right one"):
          machine.succeed("echo -n probepass > /tmp/probe.key")
          status, out = machine.execute(
              f"systemd-cryptsetup attach probe /dev/vdc /tmp/probe.key fixate-volume-key={zero},headless=true 2>&1"
          )
          print(out)
          assert status != 0, "a wrong digest was accepted"
          assert "does not match the expectation" in out, out
          good = volume_key_digest("/dev/vdc", "/tmp/probe.key", "probe")
          machine.succeed(
              f"systemd-cryptsetup attach probe /dev/vdc /tmp/probe.key fixate-volume-key={good},headless=true"
          )
          machine.succeed("systemd-cryptsetup detach probe")

      with subtest("a foreign volume in the root's place: the TPM refuses the real key"):
          boot_once("(foreign)")
          machine.wait_for_console_text("Please enter passphrase for disk cryptroot")
          machine.send_console("foreignpass\n")
          machine.wait_for_unit("multi-user.target")
          machine.succeed("test -e /foreign-root")
          pcr = pcr15()
          assert f"15: 0x{zero}" not in pcr, pcr
          refused_on_policy("${attachRoot}")

      with subtest("an unlock without a measurement stops the boot in the initrd, with no shell"):
          boot_once("(unmeasured)")
          machine.wait_for_console_text(refused, timeout=300)
          machine.wait_for_console_text("Reached target Emergency Mode", timeout=300)
          assert not shell_answers(), "the initrd gave a shell after the failed check"

      # sulogin writes its refusal to the display, which the serial log does
      # not carry. So the probe above is a behaviour check, and this boot
      # shows that it does find a shell where one is allowed.
      with subtest("the shell probe finds the emergency shell when it is allowed"):
          machine.crash()
          machine.start()
          machine.wait_for_unit("multi-user.target")
          boot_once("(unmeasured-open)")
          machine.wait_for_console_text(refused, timeout=300)
          machine.wait_for_console_text("Reached target Emergency Mode", timeout=300)
          assert shell_answers(), "the probe did not reach the allowed emergency shell"
    '';
}
