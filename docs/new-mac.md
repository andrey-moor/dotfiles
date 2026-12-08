# New Mac

The runbook for a new workstation Mac, managed by nix-darwin and home-manager.
It covers what `just switch` sets up and, more importantly, what it cannot.
`hosts/<host>/README.md` lists only what differs on one machine. behemoth's is
`hosts/behemoth/README.md`.

A server Mac (`modules/darwin/server.nix`) has no casks and no GUI apps. For
it, the steps below stop at step 5, plus FlakeHub if the host declares the
Linux builder.

Last checked against the real machine: 2026-11-15.

## What is managed where

| Layer | Managed by | Declared in |
|---|---|---|
| Nix itself | Determinate Nix module | `modules/darwin/default.nix` |
| Linux builder | Determinate Nix module | the host file, `hosts/<host>/default.nix` |
| System settings, user, login shell, sudo Touch ID | nix-darwin | `modules/darwin/default.nix` |
| GUI apps and a few CLI tools | Homebrew, pinned by flake inputs | `modules/darwin/workstation.nix`, `modules/darwin/homebrew.nix` |
| CLI tools, shell, editors, agents | home-manager | `home/` bundles, imported by `modules/darwin/workstation.nix` |
| Background services | launchd agents and daemons | `modules/darwin/`, imported by the host file |
| Editable configs (nvim, nushell, alacritty) | out-of-store symlinks | `config/` |
| Karabiner key remapping | home-manager, through the store | `config/karabiner` |
| Everything in the sections below | you, by hand | this file |

## New Mac, start to finish

The host must already be in `flake.nix`, with its host file. "Adding a host"
in `README.md` describes both.

1. **Create the macOS account as `andreym`.** It must be the first account, so
   it gets uid 501. `modules/darwin/default.nix` expects both.
2. **Install the Xcode Command Line Tools and Determinate Nix.** Homebrew
   needs the first.
   ```bash
   xcode-select --install
   curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
   ```
   Open a new terminal afterwards.
3. **Clone the repo to `~/Documents/dotfiles`.** The path is fixed in
   `flake.nix` as `dotfilesDir`. The repo is public, so HTTPS needs no key.
   Keep iCloud "Desktop & Documents Folders" sync off, or the clone ends up in
   iCloud Drive.
   ```bash
   nix run nixpkgs#git -- clone https://github.com/andrey-moor/dotfiles ~/Documents/dotfiles
   cd ~/Documents/dotfiles
   ```
4. **Bootstrap.** The script needs only Nix. Name the host, because the new
   Mac does not have its name yet. It warns that the names differ and goes on.
   ```bash
   scripts/bootstrap <host>
   ```
   This builds the system and runs the first `darwin-rebuild switch`, which
   also sets the machine's name. It
   installs Homebrew itself, so do not install Homebrew by hand. Some casks
   ask for the account password. If it stops with "Unexpected files in /etc",
   rename the files the way the message says and run it again.
5. **Log out and back in.** The login shell is now nushell.
6. **Sign in to 1Password**, then turn on two settings under Settings,
   Developer: the SSH agent and the CLI integration. The agent serves the
   items named `GitHub Personal`, `GitHub Microsoft` and `GitHub LinkedIn`.
7. **Switch the repo to SSH.**
   ```bash
   git remote set-url origin git@github.com:andrey-moor/dotfiles.git
   ```
8. **Restore the sops admin key**, on the Mac where `secrets/` is edited. It
   is the 1Password Secure Note "sops age key (dotfiles admin)". Save it as
   `~/Library/Application Support/sops/age/keys.txt` with mode 600. Check it
   from nushell. No output means it decrypts.
   ```nu
   sops -d secrets/wayvnc.yaml | ignore
   ```
9. **Log in to FlakeHub** if the host declares the native Linux builder.
   Access is granted per account.
   ```bash
   determinate-nixd login
   determinate-nixd version   # lists the enabled features
   ```
10. Work through **Manual installs**, **Sign-ins** and **Permissions** below,
    then what the host's own README adds.

From then on, `just switch` applies changes. Only the owner runs it.

## Manual installs

### Apps Homebrew cannot provide

`scripts/doctor` reads the two tables below. Each row with an
`/Applications/...app` cell is an app it expects, and a `*` stands for a
version in the name.

| App | Why manual | Where | Installed as |
|---|---|---|---|
| Xcode | Installed as `Xcode-26.3.app`. | App Store (id 497799835) or developer.apple.com | `/Applications/Xcode*.app` |
| Google AI Edge Foresight | No Homebrew cask, not in the App Store. On trial as a meeting note-taker. It updates itself. | developers.google.com/edge/foresight. Copy `Foresight.app` to `/Applications`. | `/Applications/Foresight.app` |

### Mac App Store

`modules/darwin/workstation.nix` does not set `masApps`, on purpose. Once
`masApps` lists one app, the pinned Homebrew uninstalls at each switch every
App Store app that `mas list` shows and the list lacks. `mas list` sees only
apps Spotlight has indexed. On behemoth on 2026-12-07 it confirmed the ids of
6 of these 12 apps and of Xcode. Declaring all 13 needs every id confirmed
first. Install these from the App Store, or with
`nix run nixpkgs#mas -- install <id>`.

| App | id | Installed as |
|---|---|---|
| 1Password for Safari | 1569813296 | `/Applications/1Password for Safari.app` |
| Asobi | 6754204833 | `/Applications/Asobi.app` |
| Craft Web Clipper | 6748613311 | `/Applications/Craft Web Clipper.app` |
| Instapaper | 288545208 | `/Applications/Instapaper.app` |
| Kagi for Safari | 1622835804 | `/Applications/Kagi for Safari.app` |
| Numbers Creator Studio | 361304891 | `/Applications/Numbers Creator Studio.app` |
| Obsidian Web Clipper | 6720708363 | `/Applications/Obsidian Web Clipper.app` |
| Okta Verify | 490179405 | `/Applications/Okta Verify.app` |
| Raycast Companion | 6738274497 | `/Applications/Raycast Companion.app` |
| Screens 5 | 1663047912 | `/Applications/Screens 5.app` |
| Things 3 | 904280696 | `/Applications/Things3.app` |
| uBlock Origin Lite | 6745342698 | `/Applications/uBlock Origin Lite.app` |

### Developer tools kept outside Nix

Nix installs `rustup`, `uv` and `nodejs`. What they install afterwards is
per-project state and is not declared.

| Tool | Installed with | Notes |
|---|---|---|
| Rust stable toolchain | `rustup default stable` | Needed once. Projects with a `rust-toolchain` file fetch their own version. |
| Rust Linux target | `rustup target add aarch64-unknown-linux-gnu` | For cross builds |
| maturin, resvg, tauri-cli | `cargo install` | From crates.io |
| Personal tools | `cargo install --path`, `uv tool install` | Built from their own repos. `cargo install --list` and `uv tool list` on the old Mac show them. |

## Sign-ins

These hold tokens that no file in this repo can supply.

| Service | How |
|---|---|
| 1Password | App, then the two Developer settings in step 6 |
| FlakeHub | `determinate-nixd login` |
| Tailscale | App. rocinante is reached over it. |
| GitHub CLI | `gh auth login` |
| Atuin | `atuin login`, then `atuin sync` |
| Claude Code | `claude`, then `/login` |
| Codex | `codex login`, with the ChatGPT plan. The ChatGPT app shares that login. Other providers: "Local models and the LLM gateway" in `hosts/behemoth/README.md`. |
| Google Cloud, Azure | `gcloud auth login`, `az login` |

App accounts and licences (Raycast, Obsidian, Craft, Fantastical, Granola,
Things, Parallels, Little Snitch, Mullvad, ChatGPT) are signed in
inside each app.

## Permissions

macOS asks for these once. All are under System Settings, Privacy & Security.

| Permission | For | Why |
|---|---|---|
| App Management | The terminal that runs `just switch` (Ghostty) | home-manager copies Nix apps into `~/Applications/Home Manager Apps`. Without it the switch stops with a message. |
| Input Monitoring, driver extension | Karabiner-Elements | Key remapping |
| Network extension | Little Snitch, Tailscale, Mullvad | Each app prompts on first launch |

## Config that is not in this repo

| What | Where it lives | How to carry it over |
|---|---|---|
| Raycast settings and extensions | Raycast's own store | Raycast Settings, Advanced, Export and Import |
| Little Snitch rules | Little Snitch | Its own backup and restore |
| Extra SSH hosts | `~/.ssh/extra_config` | Copy by hand. It is private, and this repo is public. |
| Codex provider config | `~/.codex/config.toml`, `~/.codex/azure.config.toml`, `~/.codex/model-catalog.json` | Copy by hand. They name a private Azure endpoint, and this repo is public. |
| Project LaunchAgents | `~/Library/LaunchAgents/com.andreym.*.plist` | Each belongs to a project, which installs it. One of them expects an npm-installed `codex` at `/opt/homebrew/bin/codex`. |
| npm global packages `gsd-pi` and `xcodebuildmcp` | `/opt/homebrew/lib/node_modules` | `npm install -g` by hand, from before Nix led on PATH. They sit in Homebrew's `node`, which no file declares. Homebrew installed it only as a dependency of `agent-browser` and `firebase-cli`. A new `npm install -g` goes to `~/.npm-global`, set in `config/nushell/env.nu`. |
| Dock layout | macOS | Arrange it by hand. `modules/darwin/default.nix` sets the Dock's size and behaviour, not which apps are in it. |

## Apps upgraded while running

`just switch` upgrades Homebrew casks. An upgrade replaces the app on disk
while the old copy keeps running. macOS then no longer trusts the running
copy, and what breaks depends on the app:

| App | What broke on 2026-11-16 |
|---|---|
| Ghostty | It filters key presses for its global shortcut. macOS refused the old copy, and every key press on the Mac was dropped. |
| LM Studio | Model loads failed with "file not found". |

The switch now ends with a warning that names each such app. Quit and reopen
every app it lists. If the keyboard is already dead, quit Ghostty with the
mouse. LM Studio's server ignores a normal quit:

```bash
launchctl kickstart -k gui/$(id -u)/org.nixos.lmstudio-server
```

`scripts/stale-apps` does the comparing, and `modules/darwin/homebrew.nix`
runs it before and after Homebrew.

## Sources pinned by hand

These are pinned in the repo, and no updater watches them. The weekly lock
pull request covers `flake.lock` only, and Renovate covers container images
and GitHub Actions only. Bump each by hand. The Linux hosts' list is in the
root `README.md`.

| Source | Pinned in | How to bump |
|---|---|---|
| hunk | `packages/hunk` | Update `version` and the four `sha256` values |
| GhidraMCP extension | `overlays/ghidra-extensions/ghydramcp.nix` | Update `version` and the hash |
| bat theme | `home/shell/bat.nix` | Update `rev` and `sha256` |
| nu_scripts | `home/shell/nushell.nix` | Update `rev` and `sha256`, see the comment there |
| Copilot CLI | `home/dev/copilot-pin.json` | `just bump-copilot` |
| MCP servers (kagimcp, mcp-server-fetch, mcpvault) | `home/dev/claude.nix` | Update the version in each server's arguments |
## Things that are deliberately not reproducible

- **Homebrew casks marked `auto_updates`.** Those apps update themselves
  between switches.
