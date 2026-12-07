# Rocinante

> **⚠️ FROZEN (2026-07): do not run `omarchy-update` or system updates on this install.**
> This Omarchy system is being replaced by NixOS on the second NVMe
> (see `docs/superpowers/specs/2026-07-23-environment-refactor-design.md`).
> It remains the fallback of record until 30 days after cutover.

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
| `secureboot.nix` | lanzaboote. Keys are made and enrolled on the machine |
| `unlock.nix` | TPM2 unlock bound to PCR 7 and PCR 15, and the `luks-tpm2-enroll` command |

The second disk is not in the configuration. Nothing formats it.

What a restart does, with nobody at the machine: the firmware boots
lanzaboote's signed systemd-boot, the TPM releases the disk key, greetd logs
the user in, Hyprland starts and locks the screen at once, then creates the
headless output `VNC`, and wayvnc serves it on `127.0.0.1:5900`. Tailscale
and sshd come up in parallel.

## Tests

| Check | Question | Runs |
|---|---|---|
| `nix build .#nixosConfigurations.rocinante.config.system.build.toplevel` | Does the whole system build? | CI `build-rocinante-nixos` |
| `checks.x86_64-linux.rocinante-desktop` | Does a boot end in a locked Hyprland session, with the headless output, wayvnc on loopback only and asking for a password, sshd, tailscaled and Docker? | CI `test-rocinante-desktop` |
| `checks.x86_64-linux.rocinante-unlock` | Does the root volume unlock by TPM with the host's options and enroll command, and does the TPM refuse once a volume was unlocked? | `.github/workflows/unlock.yaml`, when the unlock files or `flake.lock` change |

The VM tests need x86_64 Linux with KVM. Before the re-image the Arch install
can run them: `nix build .#checks.x86_64-linux.rocinante-desktop -L`.
`nixos-rebuild build-vm --flake .#rocinante` would boot the desktop for a look
by eye, without disko, LUKS or lanzaboote.

Not covered by any test: Secure Boot key enrollment, PCR 7 under Secure Boot
with the machine's own keys, the lanzaboote stub measuring the volume key,
the disko layout, the real firmware TPM, the Wi-Fi card, and the GPU.

## Install

The install writes NixOS onto the disk that Arch does not use, from the
running Arch system, over Tailscale ssh. Arch stays bootable on its own disk
until NixOS is proven. One visit to the machine cannot be avoided: Secure
Boot keys can only be enrolled after someone clears the factory keys in the
firmware menu.

Steps marked **unverified** have not been tried on this machine.

### Phase 0: from the Mac, before the install

The branch with this configuration must be on `main`, and CI green on
`build-rocinante-nixos` and `test-rocinante-desktop`. The install reads
`github:andrey-moor/dotfiles`.

**Host key.** The new system decrypts its sops secrets with its ssh host
key, so the key is made first and kept in 1Password.

```bash
mkdir -m 700 /tmp/rocinante-host
ssh-keygen -t ed25519 -N '' -C root@rocinante -f /tmp/rocinante-host/ssh_host_ed25519_key
# Store both halves in 1Password, for example as the SSH key item "rocinante-host-key".
nix run nixpkgs#ssh-to-age -- < /tmp/rocinante-host/ssh_host_ed25519_key.pub   # prints age1...
rm -r /tmp/rocinante-host
```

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

From the Mac, write the recovery passphrase and the host key to rocinante. This
way the secrets never touch a disk on the Mac:

```bash
op read "op://Private/rocinante-luks-recovery/password" | tr -d '\n' \
  | ssh rocinante 'umask 077; cat > /tmp/luks-recovery.key'
op read "op://Private/rocinante-host-key/private key?ssh-format=openssh" \
  | ssh rocinante 'umask 077; cat > /tmp/ssh_host_ed25519_key'
```

Back on rocinante:

```bash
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
#    off, so this slot protects nothing. Phase 3 replaces it. Whether PCR 7
#    reads the same under NixOS as under Arch is unverified.
sudo systemd-cryptenroll --unlock-key-file=/tmp/luks-recovery.key \
  --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-main-luks

# 6. Remove the secrets.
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
machine stays down until someone presses the power button. On the first boot
lanzaboote makes its keys and reboots once, which uses up the one-shot entry,
so the trial ends back in Arch.

```bash
sudo efibootmgr                                  # write down BootOrder
sudo efibootmgr --create --disk "$(readlink -f "$SPARE")" --part 1 \
  --label "NixOS rocinante" --loader '\EFI\BOOT\BOOTX64.EFI'
sudo efibootmgr --bootorder <the BootOrder written down above>
sudo efibootmgr --bootnext <the number of the new entry>
sudo systemctl reboot
```

### Phase 2: the visit, about 15 minutes

1. Attach a monitor and a keyboard. Reboot and open the firmware menu.
2. Set a firmware administrator password.
3. Clear the Secure Boot keys so the firmware enters Setup Mode. Keep the
   Secure Boot setting itself enabled, so enforcement starts once the keys are
   enrolled. The menu wording on this firmware is unverified.
4. Pick the spare disk in the firmware boot menu. Do not change the boot order yet.
5. If a passphrase prompt appears, type the recovery passphrase.
6. The first boot makes the Secure Boot keys, prepares their enrollment and
   reboots by itself. On the next boot systemd-boot enrolls the keys
   (`secure-boot-enroll = force` in loader.conf, from lanzaboote).
7. Pick the spare disk again if the firmware returns to Arch.
8. If `tailscale status` at the console shows the machine logged out, run
   `sudo tailscale up` and finish the login it prints. The user password is
   the one from Phase 0.
9. From the Mac: `ssh rocinante bootctl status` must report Secure Boot enabled
   (user mode).
10. Put the spare disk first in the firmware boot order. Detach the monitor.

### Phase 3: the final unlock policy, over ssh

```bash
ssh rocinante
sudo luks-tpm2-enroll        # asks for the recovery passphrase
sudo systemctl reboot
```

`luks-tpm2-enroll` (from `unlock.nix`) wipes every TPM slot and enrolls one
bound to PCR 7 and to PCR 15 at all zeros. `unlock.nix` explains the policy.
The passphrase slot stays.

### Checks after the install

From the Mac, after the reboot:

```bash
ssh rocinante 'bootctl status | grep -i "secure boot"'                  # enabled (user)
ssh rocinante 'sudo cryptsetup luksDump /dev/disk/by-partlabel/disk-main-luks | grep -A6 systemd-tpm2'
ssh rocinante 'systemd-analyze pcrs 15'                                 # not all zeros
ssh rocinante 'sudo grep volume-key /run/log/systemd/tpm2-measure.log'
ssh rocinante 'systemctl is-active tailscaled sshd greetd docker'
ssh rocinante 'systemctl --user is-active hyprland-session.target wayvnc'
ssh rocinante 'pgrep -x hyprlock'                                       # locked
ssh rocinante "ss -Htln 'sport = :5900'"                                # 127.0.0.1 only
ssh rocinante 'fwupdmgr get-updates'                                    # BIOS newer than 03.04?
```

`systemd-analyze pcrs 15` showing a non-zero value is the proof that
lanzaboote's stub makes systemd measure the volume key. That is unverified
until this check passes. If it shows zeros, the PCR 15 defence is not working:
read `unlock.nix` again before trusting the machine away from home.

Last: one cold restart from the Mac (`ssh rocinante sudo systemctl reboot`)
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
3. The Arch disk can then be wiped. What it is used for afterwards is a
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
list) update always does. After one, the TPM refuses the key and the machine
waits at the passphrase prompt. So before any firmware or dbx update:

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
