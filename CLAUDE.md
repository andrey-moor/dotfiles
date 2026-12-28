# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
just switch          # Build and apply this machine's configuration
just build           # Build without applying
just doctor          # Read-only check of this Mac against the config: ok, todo, fail, skip
just ls-seed         # Back up Little Snitch, restore the list subscriptions (sudo)
just ls-status       # Little Snitch's subscribed lists and rule counts (sudo)
just update          # Update flake inputs (nixpkgs, etc.)
just fmt             # Format nix files (nixfmt over `git ls-files '*.nix'`)
just lint            # Same gate as CI: nixfmt --check + statix + deadnix + shellcheck + actionlint
just check           # nix flake check, eval tests included
just test-claude-work  # claude-work ignores inherited credentials (dummy values, no login)
```

`dot <recipe>` runs the same recipes from any directory (`dot vnc`, `dot switch`, `dot doctor`). It is a wrapper around `just` that `home/default.nix` puts on the PATH of every host.

The justfile is a menu. Each recipe calls one script under `scripts/`, where shellcheck lints the logic.
The host defaults to this machine's name, `uname -n` up to the first dot. For another host: `just --set host <name> build`.
`scripts/host` looks up which flake output holds the host. `scripts/bootstrap`, `scripts/switch` and
`scripts/build` run the matching command: `darwin-rebuild` (or `nh darwin`) for `darwinConfigurations`,
`nixos-rebuild` (or `nh os`) for `nixosConfigurations`, and the home-manager activation package
for `homeConfigurations`. `just switch --plain` skips nh. A switch stops when the host's kind does not
match `uname`, and warns when the host is not this machine. `DRY_RUN=1` prints the commands instead of
running them. rocinante is in both `nixosConfigurations` and `homeConfigurations` until its re-image.
For such a host `scripts/host` picks nixos on a machine with `/etc/NIXOS` and home anywhere else.
`HOST_KIND=nixos` or `HOST_KIND=home` overrides that, and `HOST_NIXOS_MARKER=<file>` replaces the
`/etc/NIXOS` probe for a test.

## Architecture

**Hybrid dotfiles approach:**
- **Nix (nix-darwin + home-manager)**: Packages, services, declarative configs
- **agents/**: AI agent config (AGENTS.md, skills, commands) — fanned out by home-manager as out-of-store symlinks
- **config/**: Authored configs (nvim, nushell, alacritty, karabiner, containers) — deployed by home-manager as out-of-store symlinks, edits live immediately (karabiner and containers go through the store)
- **Homebrew** (macOS only): GUI applications via casks

### Flake Structure

`flake.nix` is hand-rolled — no builder lib, no filesystem magic. It names every host explicitly:

- `darwinConfigurations.behemoth = mkDarwin ./hosts/behemoth` → `darwin.lib.darwinSystem` (nix-darwin + home-manager as a darwin module). Every Mac is one such line.
- `homeConfigurations.rocinante` → `home-manager.lib.homeManagerConfiguration` (standalone HM on the Arch install that runs there today, `hosts/rocinante/arch.nix`). Deleted on re-image day.
- `nixosConfigurations.rocinante` → `nixpkgs.lib.nixosSystem` (NixOS + home-manager as a NixOS module, sops-nix, disko, lanzaboote, nixos-hardware; `hosts/rocinante/default.nix`). The config the machine gets when it is re-imaged. One host, so no `mkNixos` helper.

Shared pieces, all inline in `flake.nix`:
- **`user`** — the one user name, bound once. Modules take it as the `user` function argument.
- **`mkPkgs system`** — `import nixpkgs` with `config.allowUnfree = true` and overlays, in order: `./overlays`, a `pkgs.main` overlay (nixpkgs master, also allowUnfree, for packages that land there first), `nur.overlays.default`.
- **`mkDarwin hostModule`** — the nix-darwin system for one Mac: `aarch64-darwin`, `mkPkgs`, the home-manager wiring with `homeBase` as shared modules, the Determinate and nix-homebrew modules, then the host module.
- **`fixtures`** — two evaluation-only Macs, `mkDarwin ./tests/hosts/newmac.nix` (a workstation) and `mkDarwin ./tests/hosts/server.nix`. Only the checks read them. They stay out of `darwinConfigurations`, so `scripts/host` never lists them.
- **`specialArgs` / `extraSpecialArgs` = `{ inherit inputs user dotfilesDir; }`** — `dotfilesDir` is derived from `user` per platform (`/Users/<user>/Documents/dotfiles` on a Mac, `/home/<user>/dotfiles` on Linux), not an option. Modules take it as a function argument.
- **`homeBase`** — `./home` (HM base: stateVersion, the nixpkgs release check, `$DOTFILES`, xdg, core packages) + `sops-nix.homeManagerModules.sops`, applied on every host.
- **`nixosBase` / `nixosArgs`** — the modules every NixOS system loads (home-manager with `homeBase`, sops-nix) and its `specialArgs`. `nixosConfigurations.rocinante` and the `rocinante-desktop` VM test both use them.
- `formatter.<system> = pkgs.nixfmt`, `devShells.<system>.default = import ./shell.nix` and `checks.<system>` (see Checks below) for `x86_64-linux`, `aarch64-linux`, `aarch64-darwin` (`x86_64-darwin` is dropped — nixpkgs 26.11 no longer evaluates it).

Each `hosts/<host>/default.nix` is a self-contained plain module: its own `imports` list plus its config. The flake only supplies `system`, `pkgs`, `user`, `dotfilesDir` and the HM wiring.

### Module System

**Importing a module is what enables it.** There is no auto-discovery and no `enable` flag on ordinary modules.

Layout:
- `home/{base,core,dev,darwin,linux}.nix` — bundles: plain `{ imports = [ ... ]; }` lists.
  - `base` — profile + shell tools every host gets, a headless server too
  - `core` — `base` plus the workstation pieces: terminal configs, GPG with the YubiKey tools, the 1Password keys and commit signing, the VPN client
  - `dev` — dev tooling every workstation gets
  - `darwin` / `linux` — platform-only members (`darwin` is for workstation Macs)
- `home/{shell,dev,apps,linux,profiles}/*.nix` — the feature files themselves. `apps` holds desktop apps that are not shell or dev tools. Today that is `firefox.nix`, Firefox's enterprise policies, imported by `home/darwin.nix`. On a Mac it sets `package = null`, so home-manager only imports the policies into the `org.mozilla.firefox` preferences domain and never touches the Firefox profile. `home/linux/firefox.nix` is still the separate Linux module.
- `modules/darwin/chrome.nix` — Chrome's enterprise policies, imported by `workstation.nix`. Chrome on macOS takes a policy as mandatory only from managed preferences, so the home-manager route of Firefox does not work. The module builds a device-scope configuration profile, `/etc/dotfiles/chrome/chrome.mobileconfig`, plus `policies.json` with the same policies. The owner installs the profile by hand in System Settings, General, Device Management, after each change (`docs/new-mac.md`, Chrome). Its identifier is fixed and its UUIDs come from a hash of the policies, so a new version replaces the old one. The build fails when the profile is not a well-formed plist or differs from the JSON. `just doctor` compares `/Library/Managed Preferences` with the JSON. The policies reach every Chrome profile, the work profile too, so sign-in and Sync stay unset and extensions go through `ExtensionSettings`, never `ExtensionInstallForcelist`. Policies Chromium calls sensitive are left out, because Chrome ignores them on a Mac without MDM.
- `modules/darwin/*.nix` — macOS system-level (nix-darwin) modules, imported explicitly by each Mac's host file. `default.nix` is every Mac's base (Determinate Nix, the user, the login shell) and sets `system.primaryUser` from the `user` argument; the other darwin modules and the host read it from there. Each Mac also imports one role: `workstation.nix` (every desktop setting, font, cask, formula and home-manager import the workstations share, by owner decision, plus `homebrew.nix`) or `server.nix` (headless: no sleep, restart after power failure, sshd, `home/base.nix` only). Host roles `containers.nix` (which also installs Rosetta), `remote-access.nix` (Screen Sharing, no sleep on power, no automatic macOS install) and `yubikey-share.nix` are imported by the host that has them. A setting only one machine has goes in its host file, as behemoth's Remote Login does.
- Where a macOS setting goes: a nix-darwin option when one exists (check it against the locked source with `nix eval .#darwinConfigurations.<host>.options.<path>.declarations`), else `system.defaults.CustomUserPreferences` with the domain and key read back from the real Mac by `defaults export`. Every desktop value in `workstation.nix` equals behemoth's on 2026-12-07. `homebrew.masApps` stays unset: once it lists one app, the pinned Homebrew's bundle cleanup uninstalls every App Store app `mas list` shows that the list lacks.
- `modules/nixos/{base,containers,desktop-hyprland,desktop-theme}.nix` — NixOS system modules, imported by `hosts/rocinante/common.nix`. They take the user name from the `user` argument.

A host imports the bundles it wants plus any one-off feature files (e.g. rocinante adds `home/dev/lmstudio.nix`).

**Adding a tool:**
1. Write `home/<category>/<tool>.nix` — a plain module, no options, no `mkIf`:
   ```nix
   { pkgs, ... }:
   {
     home.packages = [ pkgs.mytool ];
   }
   ```
2. Add it to a bundle (`home/base.nix` if a headless server needs it too, else `home/core.nix`, `home/dev.nix`, ...) if every host should have it, or to a single host's `imports` if not.
3. `just switch`.

Add an option only when two hosts need the *same* module with *different* values.

### Desktop Roles

`home/linux/desktop/` holds one plain module per desktop role: bar,
notifications, launcher, lock, idle, polkit, wallpaper, capture, clipboard,
osd, apps, webapps and look. `home/linux/desktop.nix` bundles them.
`home/linux/theme.nix` and `modules/nixos/desktop-theme.nix` carry the theme
option, and `lib/theme.nix` turns `themes/<name>/` into colours, mode and
wallpapers as plain data. The colours and the mode come from `colors.toml`, the
wallpapers from `backgrounds.json`. The compositor config is the checked-in
`modules/nixos/hypr/*.lua`, rendered by `modules/nixos/desktop-hyprland.nix`
under a generated `theme` table.

### Parameterized Modules

These 7 modules keep options, under their existing `modules.*` names. Hosts set values, imports still do the enabling. No module has an `enable` flag:

| Option path | What it configures |
|-------------|--------------------|
| `modules.linux.wayvnc` | `passwordFile`, `address` (no default, every host states it), `monitor` (the output passed as `--output`, null for wayvnc's choice) |
| `modules.nixos.desktop` | `monitor` (no default), `terminal`, `extraExecOnce` (the compositor, greeter and session) |
| `modules.nixos.desktop.theme` | `name`, `cursorSize` (the host's palette, handed to every home-manager user) |
| `modules.desktop.theme` | `name`, `cursorSize`, read-only `data` (the home-manager side the role modules read), plus `modules.desktop.terminalDesktopEntry` |
| `modules.shell.git` | `userName`, `userEmail` (no default, set once in `home/profiles/andreym.nix`, read by `git.nix` and `home/dev/jj.nix`) |
| `modules.dev.claude` | `obsidianVault` (adds the obsidian MCP server when set), `workConfigDir` (adds `claude-work` with its own config folder when set) |
| `modules.darwin.timeMachine` | `excludePaths`, `excludeContentsExcept`, `excludeNested` (Time Machine exclusions under the user's home. Every Mac leaves out `~/scratch` and every `.claude/worktrees` under `~/Documents`. behemoth adds two bytecode scratch folders until they move into `~/scratch`) |

A value no host sets is a `let` binding in its module, not an option.

### Formatting & Lint

`nix fmt` uses `pkgs.nixfmt`. `just fmt` formats. `scripts/lint` is the gate: `nixfmt --check` over `git ls-files '*.nix'`, `statix check .`, `deadnix --fail`, `shellcheck -S warning` over the tracked scripts, and `actionlint`. `just lint` and the CI `lint` job both run it. CI runs that job alongside `flake-check`, the per-host builds and `test-rocinante-desktop`. The per-host builds are one `build` job with a matrix entry per host. Its `name: build-${{ matrix.host }}` gives the check names branch protection requires (`build-behemoth`, `build-rocinante` for Arch, `build-rocinante-nixos`): a job name that uses a matrix value gets no matrix values appended. `build-rocinante-nixos` and `test-rocinante-desktop` first run `scripts/ci-free-disk`, because the runner's free disk is smaller than the closure. `.github/workflows/unlock.yaml` runs the unlock VM test when its inputs change.

`statix.toml` disables `repeated_keys` (flat dotted paths like `home.packages` / `programs.git.enable` are the nixpkgs idiom here).

### Checks

`checks.<system>` holds seven eval tests. Each one throws while it is evaluated, so `nix flake check --no-build --all-systems` (the CI `flake-check` job) runs them without building anything:

- `theme` (`tests/theme.nix`) — the theme library. `just test-theme` prints its result.
- `imports` (`tests/imports.nix`) — fails when a `.nix` file under `home/` or `modules/` is loaded by no host. It reads each configuration's module `graph`, and evaluates the home-manager user inside a nix-darwin or NixOS host again to read that graph too. The `fixtures` count as hosts, which is how `modules/darwin/server.nix` passes before a real server exists. On rocinante's re-image day it names the Arch-only home modules to delete.
- `hostnames` (`tests/hostnames.nix`) — fails when a nix-darwin or NixOS host sets a `networking.hostName` that differs from its name in `flake.nix`. `just` and `darwin-rebuild` pick the configuration by host name.
- `fixtures` (`tests/fixtures.nix`) — instantiates the system derivation of both fixture Macs without building it, then fails when the server fixture has casks or has openvpn or the YubiKey tools in its home packages, or when the workstation fixture's casks differ from behemoth's minus the ones behemoth's host roles (`containers.nix`, `yubikey-share.nix`) and `hosts/behemoth/default.nix` declare.
- `firefox` (`tests/firefox.nix`) — reads the Firefox policies of behemoth and the workstation fixture. It fails when DNS over HTTPS is not off and locked, when telemetry or studies are not disabled, when an add-on other than uBlock Origin, 1Password and Kagi Privacy Pass is force-installed, when a `Preferences` key has a prefix Firefox refuses, or when home-manager would install a Firefox package, declare a profile or write under `~/Library/Application Support/Firefox` or `Mozilla`. It also fails when the server fixture has the Firefox domain.
- `chrome` (`tests/chrome.nix`) — reads `/etc/dotfiles/chrome/policies.json` of behemoth and the workstation fixture. It fails when `DnsOverHttpsMode` is not `"off"`, when a policy that keeps data from Google changes, when a sensitive policy, `ExtensionInstallForcelist` or a `BrowserSignin` of 0 or 2 is set, when an extension other than uBlock Origin Lite, 1Password and Kagi Privacy Pass is force-installed or lacks the Chrome Web Store update URL, or when the JSON holds the user name. It also fails when the server fixture has a file under `/etc/dotfiles/chrome`.
- `claude-work` (`tests/claude-work.nix`) — reads behemoth's home-manager config. It fails when the work folder is not `.claude-work`, when `claude-work` is missing, when `CLAUDE_CONFIG_DIR` is exported for every shell, when the work folder gets the `hm` plugin or `kb` or lacks CLAUDE.md or a shared skill or command, or when the `claude-work` script keeps an inherited credential or provider switch, leaves `ANTHROPIC_CONFIG_DIR` alone or does not set argv[0]. It also fails when the newmac fixture has a work folder. `just test-claude-work` (`scripts/test-claude-work`) is the runtime half: dummy credentials and a dummy Anthropic profile against a temporary config folder, with a control run of the bare binary.

`checks.x86_64-linux` also holds two NixOS VM tests. They need x86_64 Linux with KVM, so `--no-build` only evaluates them and CI builds them in their own jobs:

- `rocinante-desktop` (`tests/rocinante-desktop.nix`) — boots `hosts/rocinante/common.nix` with the flake's `nixosBase`: greetd autologin into Hyprland, the lock at start, the headless output `VNC`, wayvnc on loopback only with a password, sshd, tailscaled, Docker.
- `rocinante-unlock` (`tests/rocinante-unlock.nix`) — a software TPM, `hosts/rocinante/unlock.nix` and the host's crypttab options: the root unlocks without a passphrase, PCR 15 is measured, and the TPM refuses a second volume enrolled with the same policy. Secure Boot and lanzaboote are not in it.

A new file is only seen by the flake once git tracks it (`git add -N` is enough).

### Mutable Configs

Frequently-edited configs live in `config/{nvim,nushell,alacritty,rex}` and are deployed by home-manager as out-of-store symlinks into `~/.config` — edits in the repo are live immediately, no apply step. Notes:
- nvim's `lazy-lock.json` writes through the symlink; commit it straight from the working copy
- nushell: only `config.nu`, `env.nu`, `catppuccin_mocha.nu` are symlinked — `history.txt` and `vendor/` stay machine-local
- `config/karabiner` (macOS) is the exception: it is deployed through the Nix store, so an edit needs `just switch`. An out-of-store symlink would point into `~/Documents`, which macOS guards per app, and Karabiner's services are not children of the terminal

### Agent Stack

`agents/` is the source of truth for AI agent config: `AGENTS.md` (global context) + `skills/` + `commands/`. Home-manager modules (`home/dev/{claude,codex,copilot,opencode}.nix`) fan it out as out-of-store symlinks — edits in the repo are live immediately, no rebuild.

- **settings.json**: declared-subset merge at activation; everything else (model, permissions, autoMode, ...) is app-owned and never touched. Never set `programs.claude-code.settings`/`.marketplaces` (makes settings.json a read-only store symlink).
- **Plugins/marketplaces**: declared in `home/dev/claude.nix` (`enabledPlugins`/`extraKnownMarketplaces`, authoritative). Add/remove = edit attrset + `just switch`; content updates via `claude plugin update`.
- **MCP servers**: same module, via `programs.mcp` (surfaced as the `hm` plugin, tools `mcp__plugin_hm_<server>__*`).
- **Work account**: `modules.dev.claude.workConfigDir` (behemoth: `.claude-work`) adds `claude-work`, the same unwrapped Claude Code with `CLAUDE_CONFIG_DIR` set to the work folder and `ANTHROPIC_CONFIG_DIR` to its `anthropic` subdirectory. It ignores inherited API keys, tokens, base URLs, provider switches and Anthropic profiles, and sets argv[0] to `claude-work` so tmux-resurrect restores it as work. The folder gets the shared skills and commands, CLAUDE.md and the declared settings plus a WORK status line, never the `hm` plugin or `kb`. `CLAUDE_CONFIG_DIR` is never exported for every shell, so bare `claude`, headless jobs and Desktop stay on `~/.claude`. `docs/new-mac.md` has the first run. `just test-claude-work` is the runtime check. nushell has `ccw` for it, next to `cc`.

## Hosts

- **behemoth**: macOS workstation (aarch64-darwin)
- **rocinante**: x86_64 Framework Desktop, accessed via Tailscale. Runs Arch Linux (Omarchy) with standalone home-manager today, and NixOS (`nixosConfigurations.rocinante`) after its re-image

### Behemoth (macOS)

Primary macOS workstation. Dotfiles at `/Users/andreym/Documents/dotfiles`.

**Build/switch:** `just switch` (runs `nh darwin switch`, or `darwin-rebuild switch` when nh is missing)

**Determinate Nix and the Linux builder:** Determinate Nix is configured through
`determinateNix.*`, not through `nix.*`. `modules/darwin/default.nix` sets
`determinateNix.enable` for every Mac. The module owns `/etc/determinate/config.json`
and `/etc/nix/nix.custom.conf`, and it sets `nix.enable = false` itself.
`determinateNix.determinateNixd.builder` in `hosts/behemoth/default.nix` declares
Determinate's native Linux builder and its size, so `nix build` for aarch64-linux derivations runs
locally on this Mac. Access to that builder is granted per FlakeHub account, not by
configuration. Run `determinate-nixd version` to see which features are enabled.

**New Mac:** `docs/new-mac.md` is the runbook. It lists what Nix cannot declare
(manual apps, App Store apps, sign-ins, permission prompts) and must be kept current when
such a thing is added. `scripts/doctor` (`just doctor`) is the read-only judge: one
`nix eval` of the host gives the casks, formulae, fonts, every `system.defaults` value,
launchd labels and home-manager files it checks, so a new declaration is checked without
editing it. The manual and App Store apps it expects are the runbook table rows with an
`/Applications/...app` cell. It must stay bash 3.2, sudo-free and silent about secrets
(exit codes, counts and file existence only). `hosts/behemoth/README.md` lists only what differs on behemoth:
its host roles, the Linux builder and Mullvad.

**Time Machine:** `modules/darwin/time-machine.nix`, imported by `workstation.nix`, declares the
paths Time Machine leaves out. A host adds its own with `modules.darwin.timeMachine`. Each switch runs
`scripts/time-machine apply` as root, which excludes each declared path that exists with
`tmutil addexclusion -p` and never removes an exclusion. `DRY_RUN=1` prints the commands. asimov
(a Homebrew formula, nixpkgs lacks it) runs daily as a user agent and excludes dependency folders.
`just doctor` checks every path. The backup disk is chosen by hand, see `docs/new-mac.md`.

**Little Snitch:** `config/little-snitch/seed.lsbackup` holds the subscribed lists and rule
groups, no rules. `scripts/little-snitch` (`just ls-seed`, `just ls-status`) restores and reads it
through the app's CLI, which needs root and "Allow access via Terminal". A restore replaces the
whole configuration, so `seed` backs up to `~/Library/Application Support/dotfiles/little-snitch/`
first and refuses when the model holds rules made on the Mac, unless `--replace`. `export-seed`
regenerates the seed and refuses non-https URLs and keys the current seed lacks, so nothing
private reaches this public repo. `DRY_RUN=1` with `LS_MODEL_FILE=<json>` tests it without root.

**Homebrew:** formulae and casks are pinned by the `homebrew-core` and `homebrew-cask`
flake inputs. `cleanup = "zap"` removes anything not declared, so a cask installed by hand
with `brew install` disappears at the next switch. Declare it with `homebrew.casks` or
`homebrew.brews` instead, in `modules/darwin/workstation.nix` when every workstation Mac
should have it. An assertion in `modules/darwin/homebrew.nix` checks every declared cask and formula against
the pinned taps at eval time, so an upstream rename fails CI, not the switch. A cask upgrade
replaces an app that may still be running. The switch ends with a warning that names those apps
(`scripts/stale-apps`), and each one must be quit and reopened.

**Containers and the LLM gateway:** `config/containers/compose.yaml` is the one Compose project, applied from the Nix
store by a launchd agent (`modules/darwin/containers.nix`), so an edit needs `just switch`. Images are pinned by tag
and digest and updated by Renovate. Secrets are `op://` references in `gateway.env.tpl`, rendered by
`just gateway-secrets`. The model server (LM Studio) runs on the host, because no macOS container can use the GPU.
Codex reaches the gateway through the profile files in `home/dev/codex-gateway.nix`. `hosts/behemoth/README.md` has the details.

**YubiKey for rocinante:** `just yubikey` / `just yubikey-back` (`scripts/yubikey`).
`modules/darwin/yubikey-share.nix` declares the VirtualHere server as a root launchd
daemon that stays stopped until the script starts it. Do not open the VirtualHere app by
hand: as a user process it cannot take the key from macOS.

### Rocinante (Tailscale)

x86_64 Framework Desktop, accessed via Tailscale SSH. It runs Arch Linux (Omarchy) until it is
re-imaged as NixOS. Until then both configurations exist: `hosts/rocinante/arch.nix`
(`homeConfigurations.rocinante`) and `hosts/rocinante/default.nix` (`nixosConfigurations.rocinante`).

**Access:** `ssh rocinante` (via Tailscale SSH)
**Dotfiles:** `/home/andreym/dotfiles` (git clone)

**Build/switch:** `cd ~/dotfiles && just switch`. For a `homeConfigurations` host it runs:
```bash
nix build .#homeConfigurations.rocinante.activationPackage
HOME_MANAGER_BACKUP_EXT=backup ./result/activate  # home-manager from flake.lock
```

**Notes:**
- Native x86_64 — no Rosetta needed
- See `hosts/rocinante/README.md` for full setup instructions

**NixOS host (after the re-image):** `hosts/rocinante/default.nix` imports `hardware.nix`
(nixos-hardware's `framework-desktop-amd-ai-max-300-series`, firmware, fwupd, iwd and
networkd), `disko.nix` (one disk, LUKS2 + btrfs, the device set by the install command),
`secureboot.nix` (lanzaboote, keys made and enrolled on the machine), `unlock.nix` (TPM2
unlock bound to PCR 7 and PCR 15, the `luks-tpm2-enroll` command) and `common.nix` (user,
Tailscale, Docker, the desktop, home-manager). The VM test boots `common.nix` alone.
No monitor is attached: greetd logs the user in at boot, Hyprland locks at once and draws on a
headless output `VNC`, and wayvnc serves it on loopback, reached with `ssh -L`. The user's
password hash is a sops secret that does not exist yet: `hasPasswordSecret` in `default.nix`
stays false until the install-day commit adds `secrets/rocinante.yaml`.
`hosts/rocinante/README.md` is the install runbook and lists what to delete on re-image day.

### NixOS desktop layer

`modules/nixos/desktop-hyprland.nix` owns the compositor, greeter and session. Every other
role is a plain home-manager module under `home/linux/desktop/`, as Desktop Roles above
describes. rocinante's NixOS host imports both. `checks.theme` and `just test-theme` test the
theme library.

## Adding a host

A new workstation Mac, for example `newmac`:

1. `flake.nix`: add `newmac = mkDarwin ./hosts/newmac;` to `darwinConfigurations`.
2. `hosts/newmac/default.nix`, about 10 lines: import `modules/darwin/default.nix` and `modules/darwin/workstation.nix`, and set `networking.hostName = "newmac"` (`checks.hostnames` fails on any other value) and `networking.computerName`. `tests/hosts/newmac.nix` is the same file without the computer name. Host roles (`containers.nix`, `yubikey-share.nix`) and a Linux builder size go here too, as in `hosts/behemoth/default.nix`. Keep `default.nix` imported by the host, before the roles: moving it into `workstation.nix` puts its definitions one import level deeper and reorders list options such as `environment.systemPackages`.
3. `hosts/newmac/README.md`, optional: only what differs from the runbook in `docs/new-mac.md`.
4. `.github/workflows/ci.yaml`: one entry in the `build` job's matrix (`host`, `runner`, `attr`). Then add its check `build-newmac` to the required checks in the GitHub branch protection.
5. If needed: an ssh alias in `home/shell/ssh.nix`, and a key and a rule in `.sops.yaml` if the host holds a secret.

A headless server Mac is the same with `modules/darwin/server.nix` in place of `workstation.nix`. `tests/hosts/server.nix` is the example, and `checks.fixtures` keeps both fixtures honest.

The first switch on the machine is `scripts/bootstrap newmac` from the clone. It needs only Nix, not `just` or the dev shell, and the host name is required while the machine is still called something else. The switch sets the machine's name to `newmac`. After that `just switch` finds the host by `uname -n`. `just doctor` then lists what is left.

A NixOS host is a `nixosConfigurations.<name>` block in `flake.nix` like rocinante's (`nixosBase` plus its host directory), with a CI build job like `build-rocinante-nixos`. A Linux host with standalone home-manager is a `homeConfigurations.<name>` block like rocinante's Arch one. The scripts handle both, and both checks read them.

## Notes

- Uses Determinate Nix installer (`nix.enable = false` in darwin config)
- A new `.nix` file under `home/` or `modules/` does nothing until something imports it — add it to a bundle or a host. `checks.imports` fails until you do
- Cross-module coupling is explicit: a module that needs another imports it directly, as `modules/nixos/desktop-hyprland.nix` imports `desktop-theme.nix`
