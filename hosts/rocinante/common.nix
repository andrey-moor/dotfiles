# hosts/rocinante/common.nix -- rocinante's system minus the machine
#
# Everything here also boots in tests/rocinante-desktop.nix, a VM: the user,
# ssh and the tailnet, Docker, the Hyprland desktop on a headless output, and
# wayvnc. The parts a VM cannot have are in the files ./default.nix adds:
# ./hardware.nix, ./disko.nix, ./secureboot.nix, ./unlock.nix and the sops
# secrets.
#
# How the remote desktop comes up after a restart, with nobody at the machine:
# TPM unlock, greetd logs the user in, Hyprland starts and locks at once,
# then wayvnc serves the headless output VNC on loopback. The Mac reaches it
# through `ssh -L` over the tailnet (hosts/rocinante/README.md).

{ pkgs, user, ... }:

{
  imports = [
    ../../modules/nixos/base.nix
    ../../modules/nixos/containers.nix
    ../../modules/nixos/desktop-hyprland.nix
  ];

  # Hyprland needs it, and programs.hyprland does not turn it on. On the
  # machine the nixos-hardware profile sets it too.
  hardware.graphics.enable = true;

  # The desktop is a headless output named VNC, made at session start. A
  # fixed name means a monitor plugged in later does not change what wayvnc
  # captures. No monitor is attached to this machine.
  modules.nixos.desktop = {
    monitor = "VNC,1920x1080@60,auto,1";
    extraExecOnce = [ "hyprctl output create headless VNC" ];
  };

  # Compressed swap in memory, half the RAM, as under Arch. No disk swap, so
  # no hibernation.
  zramSwap = {
    enable = true;
    memoryPercent = 50;
  };

  # Reached only over the network, so it must never sleep: nobody could wake
  # it. hypridle's lock-before-sleep then never fires, which is fine.
  systemd.sleep.settings.Sleep = {
    AllowSuspend = "no";
    AllowHibernation = "no";
    AllowHybridSleep = "no";
    AllowSuspendThenHibernate = "no";
  };

  # sshd with keys only (modules/nixos/base.nix) answers on the tailnet. Said
  # here so the state copied from the Arch install cannot turn Tailscale SSH
  # back on and take port 22 from sshd.
  services.tailscale.extraSetFlags = [ "--ssh=false" ];

  # 1Password's desktop app needs the NixOS module, not only the package: it
  # creates the onepassword group and the setgid browser-support wrapper the
  # Firefox extension connects through, and installs the polkit policy.
  # home/linux/desktop/apps.nix starts it with the session.
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ user ];
  };

  # FIDO2 security keys in the browser. libfido2's udev rules tag the hidraw
  # nodes `uaccess`, so the seat owner gets an ACL.
  services.udev.packages = [ pkgs.libfido2 ];

  home-manager.users.${user} = {
    # home/linux.nix is the Arch bundle (it carries the Intune stack), so the
    # two Linux modules this host wants are imported one by one.
    imports = [
      ../../home/core.nix
      ../../home/dev.nix
      ../../home/dev/copilot.nix
      ../../home/dev/hunk.nix
      ../../home/dev/lmstudio.nix
      ../../home/dev/python.nix
      ../../home/linux/firefox.nix
      ../../home/linux/wayvnc.nix
      ../../home/linux/desktop.nix
    ];

    home.packages = with pkgs; [
      dnsutils
      netcat-openbsd
      grpcurl
      shellcheck
    ];

    # The password file is set in ./default.nix from sops.
    modules.linux.wayvnc = {
      address = "127.0.0.1"; # reached through an ssh tunnel, see the README
      monitor = "VNC";
    };
  };
}
