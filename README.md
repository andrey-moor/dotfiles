# Dotfiles

Nix-based dotfiles for macOS (nix-darwin) and Linux (NixOS/home-manager).

## Architecture

**Hybrid approach:**
- **Nix/home-manager**: Packages, services, and declarative configs (starship, tmux, bat, git, jj, gpg)
- **config/**: Mutable configs that change frequently (neovim/AstroVim, nushell, alacritty) — symlinked into `~/.config` by home-manager
- **Homebrew** (macOS): GUI applications via casks

`flake.nix` is hand-rolled and names every host explicitly: `darwinConfigurations.behemoth`
(nix-darwin + home-manager, one `mkDarwin ./hosts/behemoth` line),
`homeConfigurations.rocinante` (standalone home-manager on the Arch install that runs there
today) and `nixosConfigurations.rocinante` (NixOS with home-manager, for after the machine is
re-imaged, see `hosts/rocinante/README.md`). It binds the user
name once, shares a `mkPkgs` helper (allowUnfree; overlays `./overlays`, a `pkgs.main`
overlay from nixpkgs master, and NUR) and passes `{ inherit inputs user dotfilesDir; }` as
`specialArgs` / `extraSpecialArgs`.

Modules are **not** auto-discovered. `home/{base,core,dev,darwin,linux}.nix` are bundles —
plain `imports` lists over the feature files in `home/{shell,dev,apps,linux,profiles}/` — and
each `hosts/<host>/default.nix` imports the bundles it wants plus any one-off feature
files. A Mac's host file imports a role instead: `modules/darwin/workstation.nix` or
`modules/darwin/server.nix`, which carry the bundles. Importing a module is what enables it.

## Initial Setup (macOS)

`docs/new-mac.md` is the runbook for a new Mac. It covers the
bootstrap, and everything Nix cannot declare: manual apps, sign-ins and
permission prompts. `hosts/<host>/README.md` lists what differs on one machine.
The short version, for a host that is already in `flake.nix`: Setup
Assistant, `xcode-select --install`, then one pasted command that installs
Determinate Nix, clones the repo and runs `scripts/bootstrap <host>` (the
command is in the runbook, step 3). Then the steps only a person can do, and
`just doctor` until it shows no `todo` and no `fail`.

`scripts/bootstrap` needs only Nix. It takes the host name because a new Mac
does not have that name yet. The first switch sets the name and installs
Homebrew, nix-darwin and every package, `just` included. After that,
`just switch` applies changes.

`scripts/doctor` is read-only. It evaluates the host once and checks the Mac
against it: the running system, casks, fonts, every declared
`system.defaults` value, launchd jobs, home-manager's links, signing,
sign-ins it can detect, extensions and permissions. Each line is `ok`,
`todo`, `fail` or `skip`. Nobody has run it on a blank Mac yet.

Little Snitch's list subscriptions come from `config/little-snitch/seed.lsbackup`.
After the app's network extension is allowed and its Terminal access is on,
`just ls-seed` restores them and `just ls-status` shows them. The runbook,
section Little Snitch lists, has the order.

Where a Mac's settings live: `modules/darwin/default.nix` holds what every
Mac needs (Determinate Nix, the user, the login shell).
`modules/darwin/workstation.nix` holds the desktop settings, fonts, casks and
home-manager bundles of every workstation. `modules/darwin/server.nix` holds
a headless server's power and Remote Login settings. The host file holds what
one machine alone has, such as behemoth's Remote Login and Linux builder.

## Adding a host

A new workstation Mac, for example `newmac`, is three edits:

1. `flake.nix`: `newmac = mkDarwin ./hosts/newmac;` in `darwinConfigurations`.
2. `hosts/newmac/default.nix`, about 10 lines:
   ```nix
   {
     imports = [
       ../../modules/darwin/default.nix
       ../../modules/darwin/workstation.nix
     ];
     networking.hostName = "newmac";
     networking.computerName = "Newmac";
   }
   ```
   `modules/darwin/workstation.nix` brings every cask, formula and home-manager
   bundle the workstations share. Host roles such as `containers.nix` and
   `yubikey-share.nix`, and the Linux builder's size, go in the host file, as
   in `hosts/behemoth/default.nix`.
3. `.github/workflows/ci.yaml`: one entry in the `build` job's matrix. Then add
   its check, `build-newmac`, to the required checks in the branch protection.

A headless server Mac is the same, with `modules/darwin/server.nix` in place of
`workstation.nix`. It gets `home/base.nix`, no casks and no GUI apps.

Two evaluation-only Macs in `tests/hosts/`, a workstation and a server, are
built with `mkDarwin` like real hosts. `checks.<system>.fixtures` evaluates
them on every CI run and fails if either stops being this cheap. They are not
in `darwinConfigurations`, so `just` never offers them as a host.

`hosts/newmac/README.md` is optional: only what differs from `docs/new-mac.md`.
If needed, add an ssh alias in `home/shell/ssh.nix`, and a key and a rule in
`.sops.yaml` if the host holds a secret.

## Common Commands

```bash
just switch      # Apply this machine's configuration
just build       # Build without applying
just doctor      # Check this Mac against the config, list what is left (read-only)
just ls-seed     # Back up Little Snitch, then restore the list subscriptions (sudo)
just ls-status   # Show Little Snitch's subscribed lists and rule counts (sudo)
just update      # Update flake inputs (nixpkgs, etc.)
just clean       # Delete old generations (removes the rollback)
just fmt         # Format nix files (nixfmt)
just lint        # Same gate as CI: nixfmt --check + statix + deadnix + shellcheck + actionlint
just check       # nix flake check, eval tests included
```

The host is this machine's name (`uname -n` up to the first dot) unless
`just --set host <name> ...` names another. Each recipe calls a script under `scripts/`.
`switch`, `build` and `bootstrap` run `darwin-rebuild`, `nixos-rebuild` or the home-manager
activation, depending on which flake output holds the host. `just switch --plain` skips nh.
rocinante is in two outputs until its re-image. A machine that runs NixOS picks the NixOS one,
any other machine the home-manager one. `HOST_KIND=nixos just --set host rocinante build`
builds the NixOS system from anywhere.

## Mutable Configs

Neovim, nushell, and alacritty configs live in `config/` and are deployed by home-manager as out-of-store symlinks into `~/.config`. The Karabiner config also lives there, but it is deployed through the Nix store, so an edit to it needs `just switch`.

**Editing configs (e.g., neovim):**
```bash
# Edit files directly in the repo — changes are live immediately, no apply step
nvim config/nvim/lua/plugins/user.lua
```

Neovim's `lazy-lock.json` writes through the symlink, so plugin updates are committed straight from the working copy. Nushell's `history.txt` and `vendor/` stay machine-local (only the `.nu` config files are symlinked).

**Path configuration:**
- The repo path is a `dotfilesDir` string that `flake.nix` derives from the user name per
  platform (`~/Documents/dotfiles` on a Mac, `~/dotfiles` on Linux) and passes to modules
  as a `specialArgs` function argument
- `$DOTFILES` env var is exported for shell scripts

## Upgrading Packages

```bash
just update   # Update all flake inputs
just switch   # Rebuild with new versions
```

Homebrew is pinned too. Formulae and casks come from the `homebrew-core` and
`homebrew-cask` flake inputs, so `just update` is what moves them. Each
`switch` then upgrades installed packages to the pinned versions and removes
anything not declared (`cleanup = "zap"`). Casks marked `auto_updates` also
update themselves in between.

### Linux sources pinned by hand

`just update` does not move these, and no updater watches them. Bump each by
hand. The macOS list is in `docs/new-mac.md`.

| Source | Pinned in | How to bump |
|---|---|---|
| Intune Portal (rocinante) | `packages/intune-portal` | Update `version` and `sha256` from packages.microsoft.com |
| Microsoft Identity Broker (rocinante) | `packages/microsoft-identity-broker` | Update `version` and `sha256` from packages.microsoft.com |
| Arch `openssl` 3.3.2 and `opensc` 0.25.1 archives | `home/linux/intune.nix` | Held back on purpose, see the comments there. Change only with the Intune stack |
| Theme wallpapers | `themes/<name>/backgrounds.json` | Update `url` and `sha256` per entry |
| VirtualHere client (rocinante) | `packages/vhclient` | The URL is unversioned. A hash mismatch means upstream released a new build: update `sha256` and `version` |

## Initial Setup (Linux - standalone home-manager)

For non-NixOS Linux (e.g., Omarchy, Arch, Ubuntu):

**1. Install Nix (Determinate Systems installer):**
```bash
curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
```

**2. Clone this repository:**
```bash
git clone <your-repo-url> ~/dotfiles
cd ~/dotfiles
```

**3. Apply home-manager configuration:**
```bash
nix build .#homeConfigurations.rocinante.activationPackage
HOME_MANAGER_BACKUP_EXT=backup ./result/activate
```

This uses the home-manager pinned in `flake.lock`, not the one in the registry.
`scripts/bootstrap rocinante` runs the same two commands. After the first
activation, `just switch` does it.

**4. Set nushell as default shell (one-time):**
```bash
echo ~/.nix-profile/bin/nu | sudo tee -a /etc/shells
chsh -s ~/.nix-profile/bin/nu
```

Neovim/nushell/alacritty configs are symlinked from `config/` by the home-manager switch itself — no extra step.

## Directory Structure

```
.
├── flake.nix              # Flake entrypoint (every host named explicitly)
├── hosts/
│   ├── behemoth/          # macOS host (nix-darwin)
│   └── rocinante/         # x86_64 Linux host: NixOS (default.nix), Arch until the re-image (arch.nix)
├── home/                  # home-manager modules
│   ├── default.nix        # HM base, loaded on every host
│   ├── base.nix           # Bundle: profile + shell tools every host gets, a server too
│   ├── core.nix           # Bundle: base + terminals, GPG/YubiKey, 1Password keys, VPN (workstations)
│   ├── dev.nix            # Bundle: dev tooling every workstation gets
│   ├── darwin.nix         # Bundle: macOS-only members (workstation Macs)
│   ├── linux.nix          # Bundle: Linux-only members
│   ├── shell/             # Shell tools (starship, tmux, bat, gpg, ssh, etc.)
│   ├── dev/               # Dev tools (neovim, go, rust, jj, kubernetes, claude)
│   ├── apps/              # Desktop apps (Firefox policies on Macs)
│   ├── linux/             # Linux-only features (intune, wayvnc, edge, firefox)
│   └── profiles/          # User-specific configs
├── modules/darwin/        # macOS system modules (base, workstation, server, containers, homebrew, yubikey-share)
├── modules/nixos/         # NixOS system modules and the Hyprland desktop (rocinante)
├── overlays/              # nixpkgs overlays
├── packages/              # Local package definitions
├── config/                # Mutable configs (nvim, nushell, alacritty, karabiner, containers), the Little Snitch seed
├── scripts/               # Helpers: host, bootstrap, switch, build, doctor, lint, yubikey, little-snitch
├── tests/                 # Eval tests (theme, imports, hostnames, fixtures, firefox), the hosts/ fixtures, rocinante's VM tests
├── docs/new-mac.md        # New-Mac runbook
├── justfile               # Command runner
└── README.md
```

## Modules

Importing a module enables it — there is no `enable` flag on ordinary modules. The
"Imported by" column says which bundle carries it (`home/base.nix`, `home/core.nix`,
`home/dev.nix`, `home/darwin.nix`, `home/linux.nix`), which role imports it
(`workstation` is `modules/darwin/workstation.nix`) or which host imports it directly.
`core` imports `base`, so every host with `core` has both.

### Shell (`home/shell/`)
| Module | Description | Imported by |
|--------|-------------|-------------|
| `alacritty.nix` | Alacritty terminal (config from `config/alacritty`) | core |
| `atuin.nix` | Shell history sync/search | base |
| `bat.nix` | Better cat (Catppuccin theme) | base |
| `direnv.nix` | Directory-based environments | base |
| `ghostty.nix` | Ghostty terminal emulator | core |
| `git.nix` | Git configuration (**options**: the identity) | base |
| `gpg.nix` | GPG agent with Yubikey support | core |
| `lazygit.nix` | Git TUI | base |
| `nushell.nix` | Nu shell (config from `config/nushell`) | base |
| `onepassword.nix` | 1Password SSH agent, the public keys, commit signing, per-org git identities | core |
| `openvpn.nix` | OpenVPN client | core |
| `ssh.nix` | SSH client config (GitHub, FIDO2 keys) | base |
| `starship.nix` | Prompt with Nerd Font symbols | base |
| `tmux.nix` | Terminal multiplexer (Catppuccin theme) | base |
| `karabiner.nix` | Karabiner-Elements key remapping (config from `config/karabiner`, through the store) | darwin |

### Dev (`home/dev/`)
| Module | Description | Imported by |
|--------|-------------|-------------|
| `bazel.nix` | Bazel build system tools | dev |
| `claude.nix` | Claude Code CLI + agent-stack wiring (**options**) | dev |
| `codex.nix` | OpenAI Codex CLI | dev |
| `go.nix` | Go toolchain + gopls, delve | dev |
| `jj.nix` | Jujutsu VCS | dev |
| `kubernetes.nix` | kubectl, k9s, kubectx, kind, stern, kubelogin | dev |
| `neovim.nix` | Neovim + LSP deps (config from `config/nvim`) | dev |
| `nix.nix` | Nix development tools | dev |
| `opencode.nix` | OpenCode AI coding agent | dev |
| `poppler.nix` | poppler-utils (`pdftoppm`) for the word-docs skill's page previews | dev |
| `runtimes.nix` | uv and Node.js, for `uvx` and `npx` | dev |
| `rust.nix` | Rust toolchain via rustup + cargo tools | dev |
| `terraform.nix` | Terraform infrastructure tools | dev |
| `vscode.nix` | VS Code with extensions | dev |
| `codex-gateway.nix` | Codex profiles for the LLM gateway (`codex --profile local`, ...) | the containers role |
| `copilot.nix` | GitHub Copilot CLI | workstation, rocinante |
| `herdr.nix` | herdr, a terminal workspace manager for AI coding agents | workstation |
| `hunk.nix` | Review-first terminal diff viewer | workstation, rocinante |
| `lmstudio.nix` | LM Studio desktop app for local LLMs | rocinante |
| `python.nix` | Python development tools | rocinante |

### Apps (`home/apps/`)
| Module | Description | Imported by |
|--------|-------------|-------------|
| `firefox.nix` | Firefox enterprise policies: no telemetry, DoH off, strict tracking protection, cookies cleared at quit except Kagi, uBlock Origin, 1Password and Kagi Privacy Pass. On a Mac only the `org.mozilla.firefox` preferences domain, never the profile | darwin |

### Linux (`home/linux/`)
| Module | Description | Imported by |
|--------|-------------|-------------|
| `firefox.nix` | Firefox with privacy extensions (NUR) | linux, rocinante (NixOS) |
| `intune.nix` | Microsoft Intune Portal + identity brokers (**options**) | linux |
| `wayvnc.nix` | WayVNC server for Wayland remote access (**options**) | linux, rocinante (NixOS) |
| `edge.nix` | Microsoft Edge (x86_64) | rocinante (Arch) |
| `wayvnc-resolution.nix` | `cycle-resolution` and `set-resolution` scripts | rocinante (Arch) |
| `vhclient.nix` | VirtualHere USB client for `scripts/yubikey` | rocinante (Arch) |
| `desktop.nix` | Bundle of the desktop role modules in `home/linux/desktop/` | rocinante (NixOS) |
| `theme.nix` | Home-manager side of the desktop theme (**options**) | desktop |

The `linux` bundle is the Arch host's. The NixOS host imports its Linux modules one by one,
because the bundle carries the Intune stack.

### Profiles (`home/profiles/`)
| Module | Description | Imported by |
|--------|-------------|-------------|
| `andreym.nix` | Git/jj identity | base |

### Darwin (`modules/darwin/`)
| Module | Description | Imported by |
|--------|-------------|-------------|
| `default.nix` | macOS base (user and login shell, defaults, Determinate Nix, state version, HM backup ext) | every Mac host |
| `workstation.nix` | What every workstation Mac shares: casks, formulae, the home-manager bundles, copyApps | behemoth, the `newmac` fixture |
| `server.nix` | A headless Mac: no sleep, restart after power failure, sshd, `home/base.nix` only | the `server` fixture |
| `containers.nix` | One Compose project (`config/containers`), LM Studio's server via launchd, and the Codex gateway profiles | behemoth |
| `homebrew.nix` | Homebrew integration via nix-homebrew, and the check against the pinned taps | workstation |
| `yubikey-share.nix` | VirtualHere server as an on-demand root daemon, for `just yubikey` | behemoth |

### NixOS (`modules/nixos/`)
| Module | Description | Imported by |
|--------|-------------|-------------|
| `base.nix` | User, key-only sshd, Tailscale, firewall, nix settings, daily auto-upgrade | rocinante |
| `containers.nix` | Docker, rootful | rocinante |
| `desktop-hyprland.nix` | Hyprland, greetd autologin into a locked session, PipeWire, fonts (**options**) | rocinante |
| `desktop-theme.nix` | The host's theme, handed to home-manager (**options**) | desktop-hyprland |

Modules marked **options** are the parameterized ones (CLAUDE.md lists them all). They declare settings under
`modules.<category>.<name>` that hosts fill in. Everything else is a plain module.

## Adding a New Tool

1. Create a plain module — no options, no `enable`, no `mkIf`:
   ```nix
   # home/shell/mytool.nix
   { pkgs, ... }:
   {
     home.packages = [ pkgs.mytool ];
   }
   ```

2. Import it. Every host → add to a bundle (`home/base.nix` if a server needs it
   too, else `home/core.nix`, `home/dev.nix`, `home/darwin.nix`, `home/linux.nix`):
   ```nix
   imports = [
     # ...
     ./shell/mytool.nix
   ];
   ```
   One host only → add it to that host's `imports` in `hosts/<host>/default.nix`.

3. Rebuild: `just switch`.

A new `.nix` file does nothing until something imports it, and `nix flake check` fails
until something does. Add an option only when two hosts need the same module with
different values.

## Formatting & Lint

```bash
just fmt     # nixfmt over `git ls-files '*.nix'`
just lint    # nixfmt --check + statix check + deadnix --fail + shellcheck + actionlint (the CI gate)
```

`just lint` runs `scripts/lint`. CI runs the same script in a `lint` job, plus `nix flake check --no-build --all-systems`
and a build of each host from one matrix job, rocinante's NixOS system included. The flake check runs five eval tests from `tests/`: the theme
library, a test that every `.nix` file under `home/` and `modules/` is imported by a host or a fixture,
a test that each host's `networking.hostName` matches its name in `flake.nix`, a test that
the two fixture Macs in `tests/hosts/` evaluate and stay cheap (see "Adding a host"), and a test
that the Macs' Firefox policies keep DoH off, telemetry off, only the two add-ons and the profile untouched.
Two VM tests boot rocinante's NixOS pieces under KVM on x86_64 Linux:
`checks.x86_64-linux.rocinante-desktop` (autologin, lock screen, headless output, wayvnc on
loopback, sshd, Tailscale, Docker) runs in every CI run, and
`checks.x86_64-linux.rocinante-unlock` (TPM2 unlock under a software TPM) runs from
`.github/workflows/unlock.yaml` when the unlock files or `flake.lock` change.
`statix.toml` disables `repeated_keys`.
