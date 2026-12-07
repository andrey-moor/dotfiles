# hosts/rocinante/hardware.nix -- Framework Desktop, Ryzen AI Max+ 395
#
# What only this machine has: the nixos-hardware profile, firmware, the
# initrd drivers and the network cards. tests/rocinante-desktop.nix boots
# ./common.nix without this file.
#
# Kernel: the nixpkgs default. The profile below switches to the latest
# kernel only when the default is older than 6.14, and its README recommends
# 6.15 or newer. The default was 6.18 when this was written.

{ inputs, ... }:

{
  # AMD CPU and microcode, amd_pstate, amdgpu (also in the initrd, and
  # hardware.graphics), fstrim, and framework-tool.
  imports = [ inputs.nixos-hardware.nixosModules.framework-desktop-amd-ai-max-300-series ];

  # The MT7925 Wi-Fi and amdgpu firmware.
  hardware.enableRedistributableFirmware = true;

  # BIOS updates from LVFS: `fwupdmgr get-updates`. lanzaboote signs fwupd's
  # EFI program, so updates work with Secure Boot on. A BIOS update can change
  # PCR 7. Read the firmware update steps in the README first.
  services.fwupd.enable = true;

  # Drivers the initrd needs to reach the root disk and a USB keyboard at the
  # passphrase prompt. The usual list for an AMD machine with NVMe and USB4.
  # Unverified on this machine: compare with `nixos-generate-config
  # --show-hardware-config` before the install (README).
  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "thunderbolt"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];
  boot.kernelModules = [ "kvm-amd" ];

  # Network. iwd joins the Wi-Fi (the MT7925), networkd runs DHCP on it and on
  # the Realtek Ethernet port. With useNetworkd, NixOS adds a DHCP network for
  # every Ethernet and every Wi-Fi link. The Wi-Fi name and passphrase are not
  # in the repo: the install copies iwd's profile from the Arch system into
  # /var/lib/iwd (README).
  networking.useNetworkd = true;
  networking.wireless.iwd.enable = true;
  # Wait for one link, not all. The Ethernet port usually has no cable.
  systemd.network.wait-online.anyInterface = true;
}
