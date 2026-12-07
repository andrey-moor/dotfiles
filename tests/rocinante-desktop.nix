# rocinante's desktop in a VM: does a boot with nobody at the machine end in a
# locked Hyprland session that wayvnc serves on loopback only?
#
# The VM boots hosts/rocinante/common.nix, the same file the real host
# imports, with the same home-manager wiring from flake.nix. Left out are the
# parts a VM cannot have: hardware.nix, disko.nix, secureboot.nix, unlock.nix
# and the sops secrets in default.nix. In their place: a fixed VNC password
# file, a virtio GPU, and wayvnc without --gpu, since the VM has no video
# encoder.
#
# `nix build .#checks.x86_64-linux.rocinante-desktop -L` runs it. It needs
# x86_64 Linux with KVM. CI runs it in the test-rocinante-desktop job.
{
  pkgs,
  nixosArgs,
  nixosBase,
}:

let
  inherit (nixosArgs) user;
  uid = 1000; # modules/nixos/base.nix

  # Reads the server's RFB version, answers with 3.8, and prints the security
  # types the server offers. Fails when it offers none, or offers type 1
  # (None), which would mean no password.
  rfbProbe = pkgs.writers.writePython3Bin "rfb-probe" { } ''
    import socket
    import sys

    s = socket.create_connection(("127.0.0.1", 5900), timeout=10)
    server = s.recv(12)
    if not server.startswith(b"RFB "):
        sys.exit("not an RFB server: %r" % server)
    s.sendall(b"RFB 003.008\n")
    count = s.recv(1)[0]
    if count == 0:
        sys.exit("server refused the handshake")
    types = list(s.recv(count))
    print(server.decode().strip(), "security types", types)
    if 1 in types:
        sys.exit("server offers security type None")
  '';
in
{
  name = "rocinante-desktop";

  # The nodes use the pkgs runNixOSTest is called from, flake.nix's mkPkgs,
  # so they see the same overlays as the host.
  node.specialArgs = nixosArgs;

  nodes.machine =
    { ... }:
    {
      imports = nixosBase ++ [ ../hosts/rocinante/common.nix ];

      virtualisation = {
        memorySize = 6144;
        cores = 4;
        # The default -vga std has no driver Hyprland can use. virtio-gpu
        # without virgl gives a DRM device that Mesa renders to in software.
        qemu.options = [
          "-vga none"
          "-device virtio-gpu-pci"
        ];
      };

      home-manager.users.${user}.modules.linux.wayvnc = {
        passwordFile = pkgs.writeText "wayvnc-password" "vm-test-only";
        gpu = false;
      };

      environment.systemPackages = [ rfbProbe ];

      system.stateVersion = "27.05";
    };

  testScript = ''
    import json

    def as_user(command):
        return machine.succeed(
            "runuser -u ${user} -- env XDG_RUNTIME_DIR=/run/user/${toString uid} "
            + command
        )

    machine.wait_for_unit("multi-user.target")

    with subtest("sshd and tailscaled are there, Docker starts"):
        machine.wait_for_unit("sshd.service")
        machine.succeed("systemctl cat tailscaled.service")
        machine.wait_for_unit("tailscaled.service")
        machine.wait_for_unit("docker.service")
        machine.succeed("docker info")

    with subtest("greetd logs the user in and Hyprland starts"):
        machine.wait_for_unit("greetd.service")
        machine.wait_for_unit("hyprland-session.target", "${user}")

    with subtest("the session is locked from the start"):
        machine.wait_until_succeeds("pgrep -u ${user} -x hyprlock")

    with subtest("the headless output VNC exists"):
        machine.wait_until_succeeds(
            "runuser -u ${user} -- env XDG_RUNTIME_DIR=/run/user/${toString uid} "
            + "hyprctl -i 0 monitors -j | grep -q '\"VNC\"'"
        )
        monitors = json.loads(as_user("hyprctl -i 0 monitors -j"))
        names = [m["name"] for m in monitors]
        print("monitors:", names)
        assert "VNC" in names, names

    with subtest("wayvnc listens on loopback only"):
        machine.wait_for_unit("wayvnc.service", "${user}")
        machine.wait_for_open_port(5900)
        listeners = machine.succeed("ss -Htln 'sport = :5900'").strip()
        print(listeners)
        local = [line.split()[3] for line in listeners.splitlines()]
        assert local == ["127.0.0.1:5900"], local

    with subtest("an RFB handshake succeeds and asks for a password"):
        print(machine.succeed("rfb-probe"))

    machine.screenshot("rocinante-desktop")
  '';
}
