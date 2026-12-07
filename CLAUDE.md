# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
just switch          # Build and apply this machine's configuration
just build           # Build without applying
just update          # Update flake inputs (nixpkgs, etc.)
just fmt             # Format nix files (nixfmt over `git ls-files '*.nix'`)
just lint            # Same gate as CI: nixfmt --check + statix + deadnix + shellcheck + actionlint
just check           # nix flake check, eval tests included
```

The justfile is a menu. Each recipe calls one script under `scripts/`, where shellcheck lints the logic.
The host defaults to this machine's name, `uname -n` up to the first dot. For another host: `just --set host <name> build`.
`scripts/host` looks up which flake output holds the host. `scripts/bootstrap`, `scripts/switch` and
`scripts/build` run the matching command: `darwin-rebuild` (or `nh darwin`) for `darwinConfigurations`,
`nixos-rebuild` (or `nh os`) for `nixosConfigurations`, and the home-manager activation package
for `homeConfigurations`. `just switch --plain` skips nh. A switch stops when the host's kind does not
match `uname`, and warns when the host is not this machine. `DRY_RUN=1` prints the commands instead of
running them.

## Architecture

**Hybrid dotfiles approach:**
- **Nix (nix-darwin + home-manager)**: Packages, services, declarative configs
- **agents/**: AI agent config (AGENTS.md, skills, commands) — fanned out by home-manager as out-of-store symlinks
- **config/**: Authored configs (nvim, nushell, alacritty, karabiner, containers) — deployed by home-manager as out-of-store symlinks, edits live immediately (karabiner and containers go through the store)
- **Homebrew** (macOS only): GUI applications via casks

### Flake Structure

`flake.nix` is hand-rolled — no builder lib, no filesystem magic. It names every host explicitly:

- `darwinConfigurations.behemoth = mkDarwin ./hosts/behemoth` → `darwin.lib.darwinSystem` (nix-darwin + home-manager as a darwin module). Every Mac is one such line.
- `homeConfigurations.rocinante` → `home-manager.lib.homeManagerConfiguration` (standalone HM on foreign Linux; P7 will move it to NixOS)

Shared pieces, all inline in `flake.nix`:
- **`user`** — the one user name, bound once. Modules take it as the `user` function argument.
- **`mkPkgs system`** — `import nixpkgs` with `config.allowUnfree = true` and overlays, in order: `./overlays`, a `pkgs.main` overlay (nixpkgs master, also allowUnfree, for packages that land there first), `nur.overlays.default`.
- **`mkDarwin hostModule`** — the nix-darwin system for one Mac: `aarch64-darwin`, `mkPkgs`, the home-manager wiring with `homeBase` as shared modules, the Determinate and nix-homebrew modules, then the host module.
- **`specialArgs` / `extraSpecialArgs` = `{ inherit inputs user dotfilesDir; }`** — `dotfilesDir` is derived from `user` per platform (`/Users/<user>/Documents/dotfiles` on a Mac, `/home/<user>/dotfiles` on Linux), not an option. Modules take it as a function argument.
- **`homeBase`** — `./home` (HM base: stateVersion, the nixpkgs release check, `$DOTFILES`, xdg, core packages) + `sops-nix.homeManagerModules.sops`, applied on every host.
- `formatter.<system> = pkgs.nixfmt`, `devShells.<system>.default = import ./shell.nix` and `checks.<system>` (see Checks below) for `x86_64-linux`, `aarch64-linux`, `aarch64-darwin` (`x86_64-darwin` is dropped — nixpkgs 26.11 no longer evaluates it).

Each `hosts/<host>/default.nix` is a self-contained plain module: its own `imports` list plus its config. The flake only supplies `system`, `pkgs`, `user`, `dotfilesDir` and the HM wiring.

### Module System

**Importing a module is what enables it.** There is no auto-discovery and no `enable` flag on ordinary modules.

Layout:
- `home/{core,dev,darwin,linux}.nix` — bundles: plain `{ imports = [ ... ]; }` lists.
  - `core` — profile + shell tools every host gets
  - `dev` — dev tooling every host gets
  - `darwin` / `linux` — platform-only members
- `home/{shell,dev,linux,profiles}/*.nix` — the feature files themselves.
- `modules/darwin/{default,containers,homebrew,yubikey-share}.nix` — macOS system-level (nix-darwin) modules, imported explicitly by each Mac's host file. `default.nix` sets `system.primaryUser` from the `user` argument; the other darwin modules and the host read it from there.
- `modules/nixos/{base,containers,desktop-hyprland,desktop-theme}.nix` — NixOS system modules. No host imports them yet. The NixOS desktop layer waits for rocinante's NixOS config.

A host imports the bundles it wants plus any one-off feature files (e.g. rocinante adds `home/dev/lmstudio.nix`).

**Adding a tool:**
1. Write `home/<category>/<tool>.nix` — a plain module, no options, no `mkIf`:
   ```nix
   { pkgs, ... }:
   {
     home.packages = [ pkgs.mytool ];
   }
   ```
2. Add it to a bundle (`home/core.nix`, `home/dev.nix`, ...) if every host should have it, or to a single host's `imports` if not.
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

These 8 modules keep options, under their existing `modules.*` names. Hosts set values, imports still do the enabling. No module has an `enable` flag:

| Option path | What it configures |
|-------------|--------------------|
| `modules.darwin.homebrew` | `casks`, `brews`, `masApps` |
| `modules.linux.intune` | `debug` |
| `modules.linux.wayvnc` | `passwordFile`, `address` (no default, every host states it), `monitor`, `gpu`, `renderCursor` |
| `modules.nixos.desktop` | `monitor`, `terminal`, `greeting`, `extraExecOnce` (the compositor, greeter and session) |
| `modules.nixos.desktop.theme` | `name`, `cursorSize` (the host's palette, handed to every home-manager user) |
| `modules.desktop.theme` | `name`, `cursorSize`, read-only `data` (the home-manager side the role modules read), plus `modules.desktop.terminalDesktopEntry` |
| `modules.shell.git` | `userName`, `userEmail`, `signingKey`, `signingFormat`, `signer` |
| `modules.dev.claude` | `obsidianVault` (adds the obsidian MCP server when set) |

A value no host sets is a `let` binding in its module, not an option.

### Formatting & Lint

`nix fmt` uses `pkgs.nixfmt`. `just fmt` formats. `scripts/lint` is the gate: `nixfmt --check` over `git ls-files '*.nix'`, `statix check .`, `deadnix --fail`, `shellcheck -S warning` over the tracked scripts, and `actionlint`. `just lint` and the CI `lint` job both run it. CI runs that job alongside `flake-check` and the two per-host builds.

`statix.toml` disables `repeated_keys` (flat dotted paths like `home.packages` / `programs.git.enable` are the nixpkgs idiom here).

### Checks

`checks.<system>` holds three eval tests. Each one throws while it is evaluated, so `nix flake check --no-build --all-systems` (the CI `flake-check` job) runs them without building anything:

- `theme` (`tests/theme.nix`) — the theme library. `just test-theme` prints its result.
- `imports` (`tests/imports.nix`) — fails when a `.nix` file under `home/` or `modules/` is loaded by no host. It reads each configuration's module `graph`, and evaluates the home-manager user inside a nix-darwin or NixOS host again to read that graph too. An allow-list in the file covers the NixOS desktop layer, which has no host yet. Delete the list when rocinante's NixOS config imports that layer.
- `hostnames` (`tests/hostnames.nix`) — fails when a nix-darwin or NixOS host sets a `networking.hostName` that differs from its name in `flake.nix`. `just` and `darwin-rebuild` pick the configuration by host name.

A new file is only seen by the flake once git tracks it (`git add -N` is enough).

### Mutable Configs

Frequently-edited configs live in `config/{nvim,nushell,alacritty}` and are deployed by home-manager as out-of-store symlinks into `~/.config` — edits in the repo are live immediately, no apply step. Notes:
- nvim's `lazy-lock.json` writes through the symlink; commit it straight from the working copy
- nushell: only `config.nu`, `env.nu`, `catppuccin_mocha.nu` are symlinked — `history.txt` and `vendor/` stay machine-local
- `config/karabiner` (macOS) is the exception: it is deployed through the Nix store, so an edit needs `just switch`. An out-of-store symlink would point into `~/Documents`, which macOS guards per app, and Karabiner's services are not children of the terminal

### Agent Stack

`agents/` is the source of truth for AI agent config: `AGENTS.md` (global context) + `skills/` + `commands/`. Home-manager modules (`home/dev/{claude,codex,copilot,opencode}.nix`) fan it out as out-of-store symlinks — edits in the repo are live immediately, no rebuild.

- **settings.json**: declared-subset merge at activation; everything else (model, permissions, autoMode, ...) is app-owned and never touched. Never set `programs.claude-code.settings`/`.marketplaces` (makes settings.json a read-only store symlink).
- **Plugins/marketplaces**: declared in `home/dev/claude.nix` (`enabledPlugins`/`extraKnownMarketplaces`, authoritative). Add/remove = edit attrset + `just switch`; content updates via `claude plugin update`.
- **MCP servers**: same module, via `programs.mcp` (surfaced as the `hm` plugin, tools `mcp__plugin_hm_<server>__*`).

## Hosts

- **behemoth**: macOS workstation (aarch64-darwin)
- **rocinante**: x86_64 Arch Linux (Omarchy) workstation, accessed via Tailscale

### Behemoth (macOS)

Primary macOS workstation. Dotfiles at `/Users/andreym/Documents/dotfiles`.

**Build/switch:** `just switch` (runs `nh darwin switch`, or `darwin-rebuild switch` when nh is missing)

**Determinate Nix and the Linux builder:** Determinate Nix is configured through
`determinateNix.*` in `hosts/behemoth/default.nix`, not through `nix.*`. The module
owns `/etc/determinate/config.json` and `/etc/nix/nix.custom.conf`, and it sets
`nix.enable = false` itself. `determinateNix.determinateNixd.builder` declares
Determinate's native Linux builder, so `nix build` for aarch64-linux derivations runs
locally on this Mac. Access to that builder is granted per FlakeHub account, not by
configuration. Run `determinate-nixd version` to see which features are enabled.

**New Mac:** `hosts/behemoth/README.md` is the runbook. It lists what Nix cannot declare
(manual apps, App Store apps, sign-ins, permission prompts) and must be kept current when
such a thing is added.

**Homebrew:** formulae and casks are pinned by the `homebrew-core` and `homebrew-cask`
flake inputs. `cleanup = "zap"` removes anything not declared, so a cask installed by hand
with `brew install` disappears at the next switch. Declare it in the host file instead. An
assertion in `modules/darwin/homebrew.nix` checks every declared cask and formula against
the pinned taps at eval time, so an upstream rename fails CI, not the switch. A cask upgrade
replaces an app that may still be running. The switch ends with a warning that names those apps
(`scripts/stale-apps`), and each one must be quit and reopened.

**Containers and the LLM gateway:** `config/containers/compose.yaml` is the one Compose project, applied from the Nix
store by a launchd agent (`modules/darwin/containers.nix`), so an edit needs `just switch`. Images are pinned by tag
and digest and updated by Renovate. Secrets are `op://` references in `gateway.env.tpl`, rendered by
`just gateway-secrets`. The model server (LM Studio) runs on the host, because no macOS container can use the GPU.
Codex reaches the gateway through the profile files in `home/dev/codex-gateway.nix`. The runbook has the details.

**YubiKey for rocinante:** `just yubikey` / `just yubikey-back` (`scripts/yubikey`).
`modules/darwin/yubikey-share.nix` declares the VirtualHere server as a root launchd
daemon that stays stopped until the script starts it. Do not open the VirtualHere app by
hand: as a user process it cannot take the key from macOS.

### Rocinante (Tailscale)

x86_64 Arch Linux (Omarchy) workstation, accessed via Tailscale SSH.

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

### NixOS desktop layer (no host yet)

`modules/nixos/` and the desktop pieces (`home/linux/desktop.nix`, `home/linux/desktop/`,
`home/linux/theme.nix`, `themes/`, `lib/theme.nix`) have no host. They wait for rocinante's
NixOS config. `modules/nixos/desktop-hyprland.nix` owns the compositor, greeter and session.
Every other role is a plain home-manager module under `home/linux/desktop/`, as Desktop
Roles above describes. `checks.theme` and `just test-theme` still test the theme library.
`checks.imports` allows exactly these files to stay unimported, through the list in `tests/imports.nix`.

## Adding a host

A new Mac, for example `newmac`:

1. `flake.nix`: add `newmac = mkDarwin ./hosts/newmac;` to `darwinConfigurations`.
2. `hosts/newmac/default.nix`: import `modules/darwin/default.nix` and the darwin modules it wants, set `determinateNix.enable = true` and `networking.hostName = "newmac"` (`checks.hostnames` fails on any other value), and import the home bundles under `home-manager.users.${config.system.primaryUser}`. `hosts/behemoth/default.nix` is the full example.
3. `hosts/newmac/README.md`: only what differs from the runbook in `hosts/behemoth/README.md`.
4. `.github/workflows/ci.yaml`: a `build-newmac` job like `build-behemoth`. Then add it to the required checks in the GitHub branch protection.
5. If needed: an ssh alias in `home/shell/ssh.nix`, and a key and a rule in `.sops.yaml` if the host holds a secret.

The first switch on the machine is `scripts/bootstrap newmac` from the clone. It needs only Nix, not `just` or the dev shell, and the host name is required while the machine is still called something else. The switch sets the machine's name to `newmac`. After that `just switch` finds the host by `uname -n`.

A Linux host with standalone home-manager is a `homeConfigurations.<name>` block in `flake.nix` like rocinante's, plus `hosts/<name>/default.nix`. No `nixosConfigurations` exist yet. The scripts already handle them, and both checks read them.

## Notes

- Uses Determinate Nix installer (`nix.enable = false` in darwin config)
- A new `.nix` file under `home/` or `modules/` does nothing until something imports it — add it to a bundle or a host. `checks.imports` fails until you do
- Cross-module coupling is explicit: `home/linux/wayvnc-resolution.nix` imports `home/linux/wayvnc.nix` directly
