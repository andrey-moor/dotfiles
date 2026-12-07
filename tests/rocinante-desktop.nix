# rocinante's desktop in a VM: does a boot with nobody at the machine end in a
# locked Hyprland session that wayvnc serves on loopback only, behind a
# password?
#
# The VM boots hosts/rocinante/common.nix, the same file the real host
# imports, with the same home-manager wiring from flake.nix. Left out are the
# parts a VM cannot have: hardware.nix, disko.nix, secureboot.nix, unlock.nix
# and the sops secrets in default.nix. In their place: a fixed VNC password
# file, a fixed user password for the unlock at the end, and a virtio GPU
# with no 3D, which Mesa renders to in software. wayvnc runs with --gpu, as
# on the host.
#
# When a step fails, the test prints the user journal, the Hyprland log,
# the sessions and the processes, so CI's log alone explains the failure.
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
  vncPassword = "vm-test-only";
  userPassword = "vm-user-only";

  # Logs in to wayvnc twice with Apple's Diffie-Hellman scheme (security
  # type 30), the one macOS Screen Sharing uses: first with a wrong password,
  # which must be refused, then with the right one, which must be accepted.
  # Fails when the server offers type 1 (None). The message layout is
  # neatvnc's src/auth/apple-dh.c.
  rfbProbe =
    pkgs.writers.writePython3Bin "rfb-probe"
      {
        libraries = [ pkgs.python3Packages.cryptography ];
        flakeIgnore = [ "E501" ];
      }
      ''
        import hashlib
        import secrets
        import socket
        import sys

        from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

        APPLE_DH = 30


        def recv_exact(s, n):
            buf = b""
            while len(buf) < n:
                chunk = s.recv(n - len(buf))
                if not chunk:
                    sys.exit("connection closed after %d of %d bytes" % (len(buf), n))
                buf += chunk
            return buf


        def login(user, password):
            s = socket.create_connection(("127.0.0.1", 5900), timeout=30)
            server = recv_exact(s, 12)
            if not server.startswith(b"RFB "):
                sys.exit("not an RFB server: %r" % server)
            s.sendall(b"RFB 003.008\n")
            count = recv_exact(s, 1)[0]
            if count == 0:
                sys.exit("server refused the handshake")
            types = list(recv_exact(s, count))
            print(server.decode().strip(), "security types", types)
            if 1 in types:
                sys.exit("server offers security type None")
            if APPLE_DH not in types:
                sys.exit("server does not offer Apple DH")
            s.sendall(bytes([APPLE_DH]))
            header = recv_exact(s, 4)
            g = int.from_bytes(header[0:2], "big")
            size = int.from_bytes(header[2:4], "big")
            p = int.from_bytes(recv_exact(s, size), "big")
            server_public = int.from_bytes(recv_exact(s, size), "big")
            private = secrets.randbelow(p - 2) + 1
            public = pow(g, private, p).to_bytes(size, "big")
            shared = pow(server_public, private, p).to_bytes(size, "big")
            key = hashlib.md5(shared).digest()
            creds = user.encode().ljust(64, b"\0") + password.encode().ljust(64, b"\0")
            enc = Cipher(algorithms.AES(key), modes.ECB()).encryptor()
            s.sendall(enc.update(creds) + enc.finalize() + public)
            result = int.from_bytes(recv_exact(s, 4), "big")
            s.close()
            return result


        user, password = sys.argv[1], sys.argv[2]
        if login(user, password + "-wrong") == 0:
            sys.exit("a wrong password was accepted")
        print("a wrong password was refused")
        if login(user, password) != 0:
            sys.exit("the right password was refused")
        print("the right password was accepted")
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

      # The host reads its password hash from sops (hosts/rocinante/default.nix).
      users.users.${user}.password = userPassword;

      home-manager.users.${user}.modules.linux.wayvnc.passwordFile =
        pkgs.writeText "wayvnc-password" vncPassword;

      environment.systemPackages = [ rfbProbe ];

      system.stateVersion = "27.05";
    };

  testScript = ''
    import json
    import time

    env = "XDG_RUNTIME_DIR=/run/user/${toString uid}"


    def as_user(command):
        return machine.succeed(f"runuser -u ${user} -- env {env} {command}")


    def monitors():
        return json.loads(as_user("hyprctl -i 0 monitors -j"))


    def locked():
        # Hyprland lists the session lock among the reasons a monitor cannot
        # scan out one window directly (src/output/Monitor.cpp,
        # isSolitaryBlocked, and src/ipc/s1/Commands.cpp).
        current = monitors()
        assert current, "Hyprland reports no monitors"
        return all("LOCK" in (m["solitaryBlockedBy"] or []) for m in current)


    def clients():
        return json.loads(as_user("hyprctl -i 0 clients -j"))


    def evidence():
        for command in [
            "loginctl list-sessions --no-pager",
            "loginctl session-status --no-pager",
            "systemctl --user -M ${user}@ list-units --no-pager --all 'hyprland*' 'graphical*' 'wayvnc*'",
            "systemctl --user -M ${user}@ list-units --no-pager --failed",
            "ps -eo pid,ppid,user,stat,etime,args --forest",
            "ls -l /dev/dri",
            "journalctl -b --no-pager -o short-monotonic -u greetd.service | tail -n 100",
            "journalctl -b --no-pager -o short-monotonic _UID=${toString uid} | tail -n 400",
            "tail -n 400 /run/user/${toString uid}/hypr/*/hyprland.log",
        ]:
            status, out = machine.execute(command, timeout=60)
            print(f"=== {command} (exit {status})\n{out}")


    try:
        machine.wait_for_unit("multi-user.target")

        with subtest("sshd and tailscaled are there, Docker starts"):
            machine.wait_for_unit("sshd.service")
            machine.succeed("systemctl cat tailscaled.service")
            machine.wait_for_unit("tailscaled.service")
            machine.wait_for_unit("docker.service")
            machine.succeed("docker info")

        # Hyprland starts hyprland-session.target itself once the compositor
        # runs, so the target has no job to wait on before then: poll.
        with subtest("greetd logs the user in and Hyprland starts"):
            machine.wait_for_unit("greetd.service")
            machine.wait_until_succeeds(
                "systemctl --user -M ${user}@ is-active hyprland-session.target", timeout=300
            )
            machine.wait_until_succeeds(f"runuser -u ${user} -- env {env} hyprctl -i 0 monitors -j")

        with subtest("the headless output VNC exists"):
            machine.wait_until_succeeds(
                f"runuser -u ${user} -- env {env} hyprctl -i 0 monitors -j | grep -q '\"VNC\"'"
            )
            names = [m["name"] for m in monitors()]
            print("monitors:", names)
            assert "VNC" in names, names

        with subtest("the session is locked from the start"):
            assert locked(), monitors()
            machine.wait_until_succeeds("pgrep -u ${user} -x hyprlock")
            machine.screenshot("locked")
            # The terminal binding (SUPER + RETURN in bindings.lua) must not
            # open a window while the session is locked.
            # Session autostarts such as vicinae map windows behind the lock,
            # some of them seconds after the session target is up. Wait until
            # the client list has not changed for 15 seconds, then compare
            # with the clients from before the key.
            before = sorted(c["address"] for c in clients())
            quiet = 0
            for _ in range(120):
                time.sleep(1)
                now = sorted(c["address"] for c in clients())
                quiet = quiet + 1 if now == before else 0
                before = now
                if quiet >= 15:
                    break
            assert quiet >= 15, clients()
            machine.send_key("meta_l-ret")
            time.sleep(10)
            after = clients()
            assert sorted(c["address"] for c in after) == before, after
            machine.fail("pgrep -u ${user} -x alacritty")
            assert locked(), monitors()

        with subtest("wayvnc listens on loopback only, with --gpu as on the host"):
            machine.wait_for_unit("wayvnc.service", "${user}")
            machine.wait_for_open_port(5900)
            machine.succeed("pgrep -u ${user} -af wayvnc | grep -q -- --gpu")
            listeners = machine.succeed("ss -Htln 'sport = :5900'").strip()
            print(listeners)
            local = [line.split()[3] for line in listeners.splitlines()]
            assert local == ["127.0.0.1:5900"], local

        with subtest("VNC refuses a wrong password and accepts the right one"):
            print(machine.succeed("rfb-probe ${user} ${vncPassword}"))

        # The positive control for the lock check above: the same key
        # reaches Hyprland and opens a terminal once the session is unlocked.
        with subtest("the user password unlocks, then the terminal binding works"):
            machine.send_chars("${userPassword}\n")
            machine.wait_until_succeeds("! pgrep -u ${user} -x hyprlock", timeout=60)
            assert not locked(), monitors()
            machine.send_key("meta_l-ret")
            machine.wait_until_succeeds(
                f"runuser -u ${user} -- env {env} hyprctl -i 0 clients -j | grep -qi alacritty",
                timeout=60,
            )

        machine.screenshot("rocinante-desktop")
    except Exception:
        evidence()
        raise
  '';
}
