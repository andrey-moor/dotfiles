# Rocinante

Framework Desktop: Ryzen AI Max+ 395, 128 GB, two 2 TB NVMe disks, a TPM,
Wi-Fi and a 5 GbE port, no monitor. Two configurations exist for it:

| File | Flake output | What it is |
|---|---|---|
| `arch.nix` | `homeConfigurations.rocinante` | The Omarchy (Arch) install running today, standalone home-manager. Sections "Arch" below. |
| `default.nix` | `nixosConfigurations.rocinante` | NixOS for after the re-image. Section "NixOS" below. |

`just switch` on the machine picks the NixOS one when `/etc/NIXOS` exists and the
home-manager one otherwise. `HOST_KIND=nixos` or `HOST_KIND=home` picks by hand.

# NixOS

A personal dev box. ssh and a terminal, plus a Hyprland desktop that the Mac
opens over VNC. Nobody sits at the machine.

| File | Contents |
|---|---|
| `default.nix` | Host name, sops secrets, the password switch, state version, imports |
| `common.nix` | User, ssh, Tailscale, Docker, the desktop on a headless output, wayvnc, home-manager. The VM test boots this file |
| `hardware.nix` | nixos-hardware's Framework Desktop profile, firmware, fwupd, initrd drivers, Wi-Fi (iwd) and Ethernet (networkd) |
| `disko.nix` | One disk: 2 GiB ESP, LUKS2 `cryptroot`, btrfs subvolumes `@root @home @nix @log @snapshots` |
| `secureboot.nix` | lanzaboote. Keys are made and enrolled on the machine. The `keysEnrolled` switch |
| `unlock.nix` | TPM2 unlock bound to PCR 7 and PCR 15, the initrd check that stops a boot without a PCR 15 measurement, the `luks-tpm2-enroll` and `luks-volume-key-digest` commands, the `volumeKeyDigest` value |

The second disk is not in the configuration. Nothing formats it.

What a restart does, with nobody at the machine: the firmware boots
lanzaboote's signed systemd-boot, the TPM releases the disk key, the initrd
checks that the unlock was measured into PCR 15, greetd logs the user in,
Hyprland starts already locked (`--locked-cmd hyprlock`), then creates the
headless output `VNC`, and wayvnc serves it on `127.0.0.1:5900`. Tailscale
and sshd come up in parallel.

## Privilege boundary

The user password guards sudo, the lock screen and the VNC desktop against
a person who does not know it. It is not a boundary between this user and
root. Three paths give root without it:

- The `docker` group. Docker runs rootful (`modules/nixos/containers.nix`),
  and anyone in the group can mount `/` into a container.
- `nix.settings.trusted-users` (`modules/nixos/base.nix`). A trusted user can
  hand the Nix daemon store paths and settings that run as root.
- `system.autoUpgrade` (`modules/nixos/base.nix`) builds and switches to the
  GitHub `main` branch every day, as root. Whoever can push to `main`, or
  change what it locks, controls this machine.

The network has two more points:

- The firewall trusts `tailscale0`, so every listening port is open to every
  tailnet peer the tailnet ACLs let through. The ACLs are the only filter on
  the tailnet.
- Ports that Docker publishes bypass the NixOS firewall: Docker inserts its
  own rules ahead of it, and a port published as `-p 8080:80` reaches the
  LAN. Publish on `127.0.0.1` unless the LAN should see the port.

These are owner decisions, recorded here so that nothing relies on the
password for more than it gives.

## Tests

| Check | Question | Runs |
|---|---|---|
| `nix build .#nixosConfigurations.rocinante.config.system.build.toplevel` | Does the whole system build? | CI `build-rocinante-nixos` |
| `checks.x86_64-linux.rocinante-desktop` | Does a boot end in a Hyprland session that is locked (the lock flag is set and the terminal key does nothing until the password is typed), with the headless output, wayvnc with `--gpu` on loopback only, refusing a wrong VNC password and accepting the right one, sshd, tailscaled and Docker? | CI `test-rocinante-desktop` |
| `checks.x86_64-linux.rocinante-unlock` | Does the root volume unlock by TPM with the host's options and enroll command? Is the slot bound to PCR 7 and 15? Does the TPM refuse on the PCR policy once a volume was unlocked, also after a foreign volume took the root's place? Does a boot without a measurement stop in the initrd with no shell? Does `luks-volume-key-digest` print the value `fixate-volume-key` checks? | `.github/workflows/unlock.yaml`, on every pull request |

The VM tests need x86_64 Linux with KVM. Before the re-image the Arch install
can run them: `nix build .#checks.x86_64-linux.rocinante-desktop -L`.
`nixos-rebuild build-vm --flake .#rocinante` would boot the desktop for a look
by eye, without disko, LUKS or lanzaboote.

Not covered by any test: Secure Boot key enrollment, PCR 7 under Secure Boot
with the machine's own keys, lanzaboote's stub, the disko layout and its
partition labels, `fixate-volume-key` on the root at boot, the real firmware
TPM, the Wi-Fi card, the GPU, and wayvnc's `--gpu` path with a real GPU.

## Install

The install writes NixOS onto the disk that Arch does not use, from the
running Arch system, over Tailscale ssh. Arch stays bootable on its own disk
until Phase 2 enrolls the Secure Boot keys. After that the firmware refuses
Arch's boot loader, which these keys did not sign. Going back to Arch then
needs a visit: the firmware menu, its administrator password, and Secure
Boot switched off. One visit cannot be avoided anyway: Secure Boot keys can
only be enrolled after someone clears the factory keys in the firmware menu.

Steps marked **unverified** have not been tried on this machine.

Two rules from here on:

- Never sign a debug generation. lanzaboote signs every generation it
  installs, and the TPM releases the key to any signed generation, because
  PCR 7 shows who signed the boot chain, not what it contains. A generation
  with `boot.initrd.systemd.emergencyAccess`, a debug shell or the boot menu
  editor switched on would hand out the disk to anyone at the keyboard. Try
  such changes in the VM tests, never with a switch on the machine.
- Keep the time between Phase 1 step 5 and Phase 3 short. The temporary TPM
  slot from step 5 is bound to PCR 7 while Secure Boot is off, so it
  releases the disk key to any boot medium that is started on this machine.

### Phase 0: from the Mac, before the install

The branch with this configuration must be on `main`, and CI green on
`build-rocinante-nixos`, `test-rocinante-desktop` and
`test-rocinante-unlock`. The install reads `github:andrey-moor/dotfiles`.

**Host key.** The new system decrypts its sops secrets with its ssh host
key, so the key is made first. 1Password generates it, so the private half
never touches a disk on the Mac (the `op` flags are unverified).

```bash
op item create --vault Private --category "SSH Key" --title rocinante-host-key \
  --ssh-generate-key ed25519
op read "op://Private/rocinante-host-key/public key" | nix run nixpkgs#ssh-to-age   # prints age1...
```

**The Mac's known_hosts.** Arch answers ssh with Tailscale SSH's host key,
NixOS with sshd and the key above, so ssh would refuse NixOS as a changed
host. Record the new key under a second name, and reach NixOS as
`ssh rocinante-nixos` until Phase 4. `~/.ssh/extra_config` is the part of
the ssh config that home-manager includes but does not manage.

```bash
printf 'rocinante-nixos %s\n' "$(op read 'op://Private/rocinante-host-key/public key')" \
  >> ~/.ssh/known_hosts
printf 'Host rocinante-nixos\n  HostName rocinante\n  HostKeyAlias rocinante-nixos\n  User andreym\n' \
  >> ~/.ssh/extra_config
```

In Phase 4, once Arch is gone, run `ssh-keygen -R rocinante`, rename
`rocinante-nixos` to `rocinante` in `~/.ssh/known_hosts`, and remove the
block from `~/.ssh/extra_config`.

**Recipients.** In `.sops.yaml` add the printed key as a new anchor, for
example `&rocinante-nixos`. Add it to the `secrets/wayvnc\.yaml$` rule, and add
a rule for the new file:

```yaml
  - path_regex: secrets/rocinante\.yaml$
    key_groups:
      - age:
          - *admin
          - *rocinante-nixos
```

Then re-encrypt the VNC secret for the new recipient:
`sops updatekeys secrets/wayvnc.yaml`.

**User password.** sudo and the lock screen ask for it. The configuration
reads a hash, never the password itself.

```bash
nix run nixpkgs#mkpasswd -- -m yescrypt          # type the password, copy the hash
sops secrets/rocinante.yaml                       # one line: password: <the hash>
```

Keep the password in 1Password. Then in `hosts/rocinante/default.nix` set
`hasPasswordSecret = true`. Until that line says true the host evaluates and
builds without the file, but the user has no password. Commit `.sops.yaml`,
both secret files and `default.nix` together, and merge to `main`.

**Gate: no install without the password.** This must print a path, not
`null`. With `null` the machine would come up with a lock screen nobody can
unlock and no sudo. Stop and fix it first.

```bash
nix eval --json 'github:andrey-moor/dotfiles#nixosConfigurations.rocinante.config.users.users.andreym.hashedPasswordFile'
```

**Recovery passphrase.** Make a long passphrase and store it in 1Password,
for example as "rocinante-luks-recovery". It unlocks the disk when the TPM
does not.

**Wi-Fi.** No secret is needed. The install copies iwd's profiles from the
Arch system, which uses iwd today (unverified that the profiles carry over
unchanged).

**Tailscale.** No auth key is needed either. The install copies the Arch
node's state, so NixOS is the same tailnet node. In the Tailscale admin
console, check that key expiry is disabled for rocinante.

### Phase 1: install onto the spare disk, Arch running

On rocinante, over `ssh rocinante`:

```bash
# 1. The spare disk by id. ls lists both disks: pick the one Arch does not use.
#    It must show no mountpoints.
ls -l /dev/disk/by-id/ | grep nvme-WD
findmnt -no SOURCE /                       # the Arch root, for comparison
SPARE=/dev/disk/by-id/nvme-...             # the spare disk, not a partition
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS "$SPARE"

# 2. Compare the initrd drivers in hardware.nix with what this machine needs (unverified).
nix shell nixpkgs#nixos-install-tools -c nixos-generate-config --show-hardware-config --no-filesystems
```

From the Mac, write the recovery passphrase and the host key to rocinante. They
go from 1Password straight into the ssh pipe and never touch a disk on the
Mac:

```bash
op read "op://Private/rocinante-luks-recovery/password" | tr -d '\n' \
  | ssh rocinante 'umask 077; cat > /tmp/luks-recovery.key'
op read "op://Private/rocinante-host-key/private key?ssh-format=openssh" \
  | ssh rocinante 'umask 077; cat > /tmp/ssh_host_ed25519_key'
```

Back on rocinante:

```bash
SPARE=/dev/disk/by-id/nvme-...             # the same disk as in step 1

# 3. Tailnet identity and Wi-Fi profiles from Arch. The NixOS system then
#    joins the tailnet as the same node, with the same name (unverified).
#    Arch and NixOS never run at the same time, so one identity is enough.
sudo install -d -m 700 /tmp/extra
sudo cp -a /var/lib/tailscale /tmp/extra/tailscale
sudo cp -a /var/lib/iwd /tmp/extra/iwd
sudo chown root:root /tmp/ssh_host_ed25519_key

# 4. Partition, format and install. disko-install comes from this flake's
#    locked disko. It formats only the disk named after --disk main.
sudo /nix/var/nix/profiles/default/bin/nix \
  --extra-experimental-features 'nix-command flakes' \
  run --inputs-from github:andrey-moor/dotfiles 'disko#disko-install' -- \
  --flake 'github:andrey-moor/dotfiles#rocinante' \
  --disk main "$SPARE" \
  --extra-files /tmp/ssh_host_ed25519_key /etc/ssh/ssh_host_ed25519_key \
  --extra-files /tmp/extra/tailscale /var/lib/tailscale \
  --extra-files /tmp/extra/iwd /var/lib/iwd

# 5. Optional, for the trial boot below only: a temporary TPM slot bound to
#    PCR 7, so the first boot does not wait for the passphrase. Secure Boot is
#    off, so this slot releases the key to any boot medium. Phase 3 replaces
#    it, so keep the gap short. Whether PCR 7 reads the same under NixOS as
#    under Arch is unverified.
sudo systemd-cryptenroll --unlock-key-file=/tmp/luks-recovery.key \
  --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-main-luks

# 6. disko-install leaves the volume open. Unmount whatever lsblk still
#    shows mounted on the spare disk, then close it.
lsblk -o NAME,MOUNTPOINTS "$SPARE"
sudo cryptsetup close cryptroot

# 7. Remove the secrets.
sudo shred -u /tmp/luks-recovery.key /tmp/ssh_host_ed25519_key
sudo rm -r /tmp/extra
```

disko-install leaves the firmware boot entries alone unless
`--write-efi-boot-entries` is passed, so Arch stays the default.
lanzaboote also installs systemd-boot at the fallback path
`\EFI\BOOT\BOOTX64.EFI` (read from its source, `rust/tool/systemd/src/install.rs`),
which the firmware boot menu can pick.

**With a cable instead.** nixos-anywhere also works if a cable connects the
Ethernet port to the Mac's LAN. Its kexec installer has no Wi-Fi and no
Tailscale, so it needs the cable, and it replaces the running Arch system
until the install ends. Set the disk in `disko.nix` in a local, uncommitted
change, then run from the Mac
`nix run github:nix-community/nixos-anywhere -- --flake .#rocinante --disk-encryption-keys /tmp/luks-recovery.key <local passphrase file> --extra-files <dir with etc/ssh, var/lib/tailscale, var/lib/iwd> root@<LAN address>`.
This path is unverified here.

**Trial boot, optional.** A one-shot boot entry tries NixOS from the Mac.
A power cycle returns to Arch. If NixOS does not reach the tailnet, the
machine stays down until someone presses the power button.

The first NixOS boot is not the trial. lanzaboote makes its keys, prepares
their enrollment (`prepare-sb-auto-enroll`) and reboots within seconds. The
one-shot entry is used up by then, so the machine comes back in Arch. Set
`--bootnext` a second time from Arch. The second NixOS boot is the trial.

```bash
sudo efibootmgr                                  # write down BootOrder
sudo efibootmgr --create --disk "$(readlink -f "$SPARE")" --part 1 \
  --label "NixOS rocinante" --loader '\EFI\BOOT\BOOTX64.EFI'
sudo efibootmgr --bootorder <the BootOrder written down above>
sudo efibootmgr --bootnext <the number of the new entry>
sudo systemctl reboot
# The machine returns in Arch after the key setup. Over ssh again:
sudo efibootmgr --bootnext <the same number>
sudo systemctl reboot
# This boot is the trial. From the Mac:
ssh rocinante-nixos systemctl is-system-running
```

### Phase 2: the visit, about 15 minutes

1. Attach a monitor and a keyboard. Reboot and open the firmware menu.
2. Set a firmware administrator password.
3. Clear the Secure Boot keys so the firmware enters Setup Mode. Keep the
   Secure Boot setting itself enabled, so enforcement starts once the keys are
   enrolled. The menu wording on this firmware is unverified.
4. Check the firmware's DMA protection for the USB4 ports (IOMMU, "Kernel
   DMA protection" or similar wording, unverified). It must be on, or a
   device plugged into a USB4 port can read memory, the disk key included.
5. Pick the spare disk in the firmware boot menu. Do not change the boot order yet.
6. Expect the passphrase prompt on every boot from here until Phase 3, not
   once. Clearing the factory keys changed PCR 7, and enrolling the new ones
   changes it again, so no TPM slot matches. Type the recovery passphrase
   each time.
7. If the keys were not made on a trial boot, the first boot makes them,
   prepares their enrollment and reboots by itself. On the next boot
   systemd-boot enrolls the keys (`secure-boot-enroll = force` in
   loader.conf, from lanzaboote).
8. Pick the spare disk again if the firmware returns to Arch.
9. If `tailscale status` at the console shows the machine logged out, run
   `sudo tailscale up` and finish the login it prints. The user password is
   the one from Phase 0.
10. From the Mac: `ssh rocinante-nixos bootctl status`
    must report Secure Boot enabled (user mode), and
    `ssh rocinante-nixos cat /sys/bus/thunderbolt/devices/domain0/iommu_dma_protection`
    must print 1.
11. Put the spare disk first in the firmware boot order. Detach the monitor.

### Phase 3: the final unlock policy, over ssh

```bash
ssh rocinante-nixos
# The home-manager links point into this clone (config/, agents/). Without it
# they dangle.
git clone https://github.com/andrey-moor/dotfiles ~/dotfiles
sudo luks-tpm2-enroll        # asks for the recovery passphrase
sudo systemctl reboot
```

`luks-tpm2-enroll` (from `unlock.nix`) wipes every TPM slot and enrolls one
bound to PCR 7 and to PCR 15 at all zeros. `unlock.nix` explains the policy.
The passphrase slot stays.

After that reboot, with no passphrase typed, pin the volume key and stop
unsigned images:

```bash
ssh -t rocinante-nixos sudo luks-volume-key-digest
sudo sbctl status            # on the machine: keys installed and enrolled
```

1. In `hosts/rocinante/unlock.nix` set `volumeKeyDigest` to the printed hex
   string. systemd then refuses any root volume whose key gives another
   digest (`fixate-volume-key=`). The digest is an HMAC of the volume key and
   does not reveal it.
2. In `hosts/rocinante/secureboot.nix` set `keysEnrolled = true`. From then on
   a generation that cannot be signed fails the switch instead of reaching
   the ESP unsigned.
3. Commit both, merge to `main`, then on the machine
   `sudo nixos-rebuild switch --flake github:andrey-moor/dotfiles#rocinante --refresh`
   and reboot once more. It must come back without a passphrase.

A re-encryption of the volume (`cryptsetup reencrypt`) changes the volume
key. Clear `volumeKeyDigest` and switch before it, or the next boot stops.

### Checks after the install

From the Mac, after the reboot. After Phase 4 the name is plain `rocinante`.
Commands with sudo need `ssh -t`, so sudo can ask for the password.

```bash
ssh rocinante-nixos 'bootctl status | grep -i "secure boot"'                         # enabled (user)
ssh -t rocinante-nixos 'sudo cryptsetup luksDump /dev/disk/by-partlabel/disk-main-luks | grep -A6 systemd-tpm2'   # pcrs: 7+15
ssh rocinante-nixos 'systemd-analyze pcrs 15'                                        # not all zeros
ssh rocinante-nixos 'journalctl -b -o cat | grep cryptroot-measured'                # PCR 15 holds a measurement
ssh -t rocinante-nixos 'sudo grep volume-key /run/log/systemd/tpm2-measure.log'
ssh rocinante-nixos 'systemctl is-active tailscaled sshd greetd docker'
ssh rocinante-nixos 'systemctl --user is-active hyprland-session.target wayvnc'
ssh rocinante-nixos 'hyprctl -i 0 monitors -j | grep -c LOCK'                       # 1 or more: locked
ssh rocinante-nixos "ss -Htln 'sport = :5900'"                                       # 127.0.0.1 only
ssh rocinante-nixos 'cat /sys/bus/thunderbolt/devices/domain0/iommu_dma_protection'  # 1
ssh rocinante-nixos 'fwupdmgr get-updates'                                           # BIOS newer than 03.04?
```

The initrd stops the boot when PCR 15 is still all zeros after the unlock
(`cryptroot-measured` in `unlock.nix`). So a machine that booted has a
measured volume key. The journal line above shows the check ran.

Last: one cold restart from the Mac (`ssh -t rocinante-nixos sudo systemctl reboot`)
with nobody at the machine. It must come back on the tailnet and serve VNC.

### Phase 4: retire Arch

1. Fill in the inventory below and copy what must be kept to another machine.
2. In the repo, delete the Arch host in one commit: `hosts/rocinante/arch.nix`,
   the `homeConfigurations.rocinante` block in `flake.nix`, the `nixgl` input,
   the `build-rocinante` CI job and the Arch sections of this file. `nix flake
   check` then names the home modules no host imports any more (`home/linux.nix`,
   `home/linux/{intune,edge,vhclient,wayvnc-resolution}.nix`): delete them with
   their packages and `scripts/intune-prerequisites.sh`. Remove the
   `ExecCondition` in `home/linux/wayvnc.nix`, and the old `&rocinante` age key
   from `.sops.yaml` (`sops updatekeys secrets/wayvnc.yaml`).
3. On the Mac, give NixOS the plain name: the steps at the end of Phase 0's
   "The Mac's known_hosts".
4. The Arch disk can then be wiped. What it is used for afterwards is a
   separate decision. The configuration does not reference it.

### Pre-wipe inventory

Measured on 2026-12-07 with the machine read-only. Sizes are as `du` reports
them, before btrfs compression and before layer sharing, so they add up to
more than the disk holds. Tick each line once its data is copied or judged
disposable.

- [ ] Arch disk: 1.6 TiB used of 1.9 TiB. btrfs metadata alone is 82 GiB, so
      a copy by file will be slow.
- [ ] `~/Documents`: 861 GiB
- [ ] `~/.ollama`: 193 GiB of models
- [ ] Project folders at the top of the home directory: about 91 GiB together
- [ ] `~/.copilot`: 18 GiB
- [ ] `~/.local`: 9.3 GiB (includes `~/.local/share/atuin` and keyrings)
- [ ] `~/.npm`: 7.4 GiB (a cache)
- [ ] `~/.claude`: 6.1 GiB, and `~/.codex`
- [ ] `~/.vscode-server`: 3.3 GiB
- [ ] `~/.rustup` 2.0 GiB, `~/.cargo` 701 MiB, `~/go` 872 MiB (rebuildable)
- [ ] `~/.config`: 1.8 GiB (includes 1Password, gh)
- [ ] `~/.cache`: size unknown, `du` did not finish. Includes Hugging Face models.
- [ ] Git repositories: 384 under the home directory, to depth 5. One has no
      remote at all, and two hold thousands of commits that no remote has.
      Several more have uncommitted changes or stashes. The command below lists
      them.
- [ ] Linked git worktrees
- [ ] Docker: 258 images (657 GB), 923 volumes (124.5 GB, 34 in use), 34
      containers. Images can be pulled again. Decide per volume.
- [ ] Browser profiles: Firefox 136 MiB, Chromium 151 MiB
- [ ] `~/.ssh` (`extra_config`, `known_hosts`, extra configs), `~/.gnupg`
- [ ] `~/.config/sops/age/keys.txt`: the Arch age key. Not needed after the
      move. Remove its recipient from `.sops.yaml`.
- [ ] `/var/lib/iwd` and `/var/lib/tailscale`: copied by the install
- [ ] `/var/cache/pacman/pkg` 13 GiB and `/opt` 924 MiB: not needed
- [ ] Files saved on the ESP by hand
- [ ] Timers, crontab and hand-made units in `/etc/systemd/system`

Commands, all read-only except the last:

```bash
df -h / /home /boot
du -xsh ~/.[!.]* ~/* 2>/dev/null | sort -rh | head -40
sudo du -xsh /var/lib/docker /var/lib/iwd /etc /root /opt /srv 2>/dev/null

find ~ -maxdepth 5 -name .git -type d -not -path '*/node_modules/*' | sed 's|/.git$||' | while read -r r; do
  a=$(git -C "$r" --no-optional-locks log --oneline --branches --not --remotes | wc -l)
  d=$(git -C "$r" --no-optional-locks status --porcelain | wc -l)
  s=$(git -C "$r" --no-optional-locks stash list | wc -l)
  m=$(git -C "$r" remote | wc -l)
  [ "$a$d$s" != 000 ] || [ "$m" = 0 ] && echo "$r ahead=$a dirty=$d stash=$s remotes=$m"
done
find ~ -maxdepth 6 -name worktrees -path '*/.git/*' -type d

docker system df -v | head -80
docker volume ls --filter dangling=false
docker ps -a --format '{{.Names}}\t{{.Image}}\t{{.Status}}'

du -sh ~/.ollama ~/.cache/huggingface ~/.lmstudio ~/.cache/lm-studio 2>/dev/null
find ~ -xdev -type f \( -name '*.gguf' -o -name '*.safetensors' \) -size +1G -printf '%s\t%p\n' 2>/dev/null | sort -rn | head -40

ls -la ~/.ssh ~/.config/sops/age ~/.gnupg/private-keys-v1.d ~/.local/share/keyrings
sudo ls -la /etc/ssh /var/lib/iwd /var/lib/tailscale
du -sh ~/.mozilla/firefox ~/.config/chromium 2>/dev/null
sudo ls /etc/systemd/system /etc/sddm.conf.d /etc/udev/rules.d /boot
crontab -l; systemctl --user list-timers; systemctl list-timers
pacman -Qqe > ~/pacman-explicit.txt        # writes a file
```

## Remote desktop

```bash
ssh -N -L 5901:127.0.0.1:5900 rocinante   # leave running
open -a TigerVNC --args localhost:5901    # in a second terminal
```

The VNC user is the user name and the password is the sops secret
`wayvnc-rocinante`. The desktop starts locked. Unlock it with the user
password. wayvnc resizes the headless output when the client asks for another
size (unverified with TigerVNC).

## Firmware and dbx updates

A BIOS update through fwupd can change PCR 7. A `dbx` (Secure Boot revocation
list) update always does, and so do updates to the Secure Boot `db` and `KEK`
lists, which fwupd also ships. After one, the TPM refuses the key and the
machine waits at the passphrase prompt. So before any firmware, dbx, db or
KEK update:

```bash
# 1. A temporary TPM slot bound to no PCR. Asks for the recovery passphrase.
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs= /dev/disk/by-partlabel/disk-main-luks
# 2. The update, then a reboot.
fwupdmgr get-updates
sudo fwupdmgr update
sudo systemctl reboot
# 3. Back to the real policy. This also wipes the temporary slot.
sudo luks-tpm2-enroll
```

Between step 1 and step 3 the disk is protected only by the TPM being in this
machine. Do not leave it that way.

If the TPM policy breaks while nobody is at home, the machine waits at the
passphrase prompt until someone types the recovery passphrase.

## If the TPM fails

The initrd check `cryptroot-measured` reads PCR 15 after every unlock and
stops the boot when it cannot. So with the TPM gone (broken, or switched off
in the firmware) the machine does not boot even with the recovery
passphrase. That is the price of failing closed. Recovery needs a visit:
switch Secure Boot off in the firmware menu, boot a NixOS installer, unlock
the volume with the passphrase, and repair from there.

# Arch

**Access:** `ssh rocinante` (Tailscale SSH)

## Setup

```bash
# Clone dotfiles
git clone https://github.com/andrey-moor/dotfiles ~/dotfiles
cd ~/dotfiles
git checkout main
```

### Secrets (sops-nix)

This host has its own age key. It decrypts `secrets/wayvnc.yaml` and nothing
else. Never copy the admin key from behemoth here: that key opens every secret
in the repo.

The key is `~/.config/sops/age/keys.txt` (mode 600). On a rebuilt host,
generate a new one before the first switch:

```bash
mkdir -p ~/.config/sops/age
nix shell nixpkgs#age -c age-keygen -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt
```

The command prints the public key. On behemoth, put it in `.sops.yaml` as
`&rocinante`, run `sops updatekeys secrets/wayvnc.yaml`, and commit both files.
Until that commit is pulled here, the switch fails at sops activation.

```bash
# Build and activate (also symlinks nvim/nushell/alacritty configs from config/)
nix build .#homeConfigurations.rocinante.activationPackage
HOME_MANAGER_BACKUP_EXT=backup ./result/activate
```

This takes home-manager from `flake.lock`. `nix run home-manager` would take
it from the registry instead.

Keep Determinate Nix current with `sudo determinate-nixd upgrade`. Version
3.15.2 ran out of open files at the default limit, and 3.24.2 does not.

`~/.claude/skills/<name>` entries become symlinks into `agents/skills/`. A real
folder of the same name blocks the switch, so remove any hand-installed copy
first. The repo is the source of truth for skills: edit them there.

## Remote Desktop (VNC)

WayVNC listens on `127.0.0.1:5900` only. From behemoth, open an ssh tunnel
and point TigerVNC at the local end:

```bash
ssh -N -L 5901:127.0.0.1:5900 rocinante   # leave running
open -a TigerVNC --args localhost:5901    # in a second terminal
```

The user is `andreym` and the password is the sops secret `wayvnc-rocinante`.
The address is set in `hosts/rocinante/default.nix`. WayVNC reads it from
`~/.config/wayvnc/config`, which `wayvnc.service` writes each time it starts.
A hand-started server (`wayvnc --output=VNC`) reads the same file.

## Intune Enrollment

The `intune` module provides full Nix library chain to avoid ABI issues with Arch system libs.
It runs Microsoft's x86_64 packages natively.

### 1. Install AUR Packages

```bash
yay -S microsoft-identity-broker-bin intune-portal-bin
```

Every program that runs comes from Nix: the portal, both brokers, the agent
and Edge. The two AUR packages stay for the system files that home-manager
cannot place on Arch. Those are the D-Bus activation file for the device
broker, the Intune PAM module and the Intune polkit action. Edge needs no AUR
package, because `home/linux/edge.nix` installs it.

### 2. Run Prerequisites

```bash
intune-prerequisites
```

This configures: D-Bus policy, device broker service, pcscd, PKCS#11, PAM policy,
keyring, NSS browser module (YubiKey), Azure VPN polkit rules.

### 3. Keyring Setup

```bash
seahorse  # Create "login" keyring with password
```

### 4. Enroll

```bash
intune-portal
```

### 5. Enable Agent Timer

```bash
systemctl --user enable --now intune-agent.timer
```

## Azure VPN

### 1. Install AUR Package

```bash
yay -S microsoft-azure-vpn-client-bin
```

### 2. System Prerequisites

Already handled by `intune-prerequisites` (polkit rules, network group, client ID patch, os-release VERSION):

```bash
intune-prerequisites
```

### 3. Launch

```bash
microsoft-azurevpnclient
```

## Verify

```bash
intune-status   # Check all components
intune-agent    # Run compliance check
```

## Troubleshooting

```bash
intune-logs              # Tail all logs
intune-logs --broker     # User broker only
intune-logs --device     # Device broker only

# Clear data and re-enroll
rm -rf ~/.Microsoft ~/.cache/intune-portal ~/.config/intune ~/.local/share/intune-portal
```
