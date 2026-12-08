# hosts/rocinante/disko.nix -- one NVMe disk: ESP, LUKS2, btrfs subvolumes
#
# The machine has two identical 2 TB disks, and the kernel names nvme0n1 and
# nvme1n1 can swap between boots. So the device below is a placeholder that
# names no disk. The install command sets the real one (`disko-install --disk
# main /dev/disk/by-id/...`, hosts/rocinante/README.md). It is used only to
# format. The running system finds its partitions by GPT label
# (disk-main-ESP, disk-main-luks), so nothing at boot depends on which disk
# the kernel calls what. The other disk is not part of this file, so disko
# can never format it.
#
# Unlock: the passphrase slot is the recovery path and is never removed.
# The TPM slot and its crypttab options are in ./unlock.nix.

{ inputs, ... }:

let
  # The same options on every subvolume.
  btrfsMount = [
    "compress=zstd"
    "noatime"
  ];
in
{
  imports = [ inputs.disko.nixosModules.disko ];

  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/disk/by-id/set-by-the-install-command";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          # 2 GiB, the size of the ESP on this machine today. lanzaboote keeps
          # a kernel and an initrd on it for every generation.
          size = "2G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "cryptroot";
            # The recovery passphrase, read once when the volume is formatted.
            # The install command writes it here from 1Password and deletes it
            # afterwards. It never enters the Nix store.
            passwordFile = "/tmp/luks-recovery.key";
            settings.allowDiscards = true;
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "/@root" = {
                  mountpoint = "/";
                  mountOptions = btrfsMount;
                };
                "/@home" = {
                  mountpoint = "/home";
                  mountOptions = btrfsMount;
                };
                "/@nix" = {
                  mountpoint = "/nix";
                  mountOptions = btrfsMount;
                };
                "/@log" = {
                  mountpoint = "/var/log";
                  mountOptions = btrfsMount;
                };
                "/@snapshots" = {
                  mountpoint = "/.snapshots";
                  mountOptions = btrfsMount;
                };
              };
            };
          };
        };
      };
    };
  };
}
