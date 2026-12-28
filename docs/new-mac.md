# New Mac

The runbook for a new workstation Mac, managed by nix-darwin and home-manager.
It covers what `just switch` sets up and, more importantly, what it cannot.
`hosts/<host>/README.md` lists only what differs on one machine. behemoth's is
`hosts/behemoth/README.md`.

A server Mac (`modules/darwin/server.nix`) has no casks and no GUI apps. For
it, the steps below stop at step 4, plus FlakeHub (step 8) if the host
declares the Linux builder.

Last checked against the real machine: 2026-12-07. Nobody has run this walk
on a blank Mac yet. Every step is checked against behemoth and the locked
sources only, so treat each one as unverified until a clean install has
followed it.

## What is managed where

| Layer | Managed by | Declared in |
|---|---|---|
| Nix itself | Determinate Nix module | `modules/darwin/default.nix` |
| Linux builder | Determinate Nix module | the host file, `hosts/<host>/default.nix` |
| User, login shell | nix-darwin | `modules/darwin/default.nix` (every Mac) |
| Desktop settings: Dock, Finder, keyboard, trackpad, input sources, shortcuts, menu bar clock, firewall, updates, Touch ID for sudo | nix-darwin | `modules/darwin/workstation.nix` |
| Fonts | nix-darwin, in `/Library/Fonts/Nix Fonts` | `modules/darwin/workstation.nix` |
| Chrome policies, a configuration profile you install by hand | nix-darwin, in `/etc/dotfiles/chrome` | `modules/darwin/chrome.nix` |
| Remote Login and its key | nix-darwin | the host file (behemoth only today) |
| Power and Remote Login on a server | nix-darwin | `modules/darwin/server.nix` |
| GUI apps and a few CLI tools | Homebrew, pinned by flake inputs | `modules/darwin/workstation.nix`, `modules/darwin/homebrew.nix` |
| CLI tools, shell, editors, agents | home-manager | `home/` bundles, imported by `modules/darwin/workstation.nix` |
| Background services, Rosetta | launchd agents and daemons, an activation step | `modules/darwin/`, imported by the host file |
| Editable configs (nvim, nushell, alacritty) | out-of-store symlinks | `config/` |
| Karabiner key remapping | home-manager, through the store | `config/karabiner` |
| Everything in the sections below | you, by hand | this file |

`scripts/doctor` (`just doctor`) checks a Mac against all of it and prints
what is left. Each line says `ok`, `todo` (a step only you can do, with where
to do it), `fail` (something the config should have produced) or `skip`.

## New Mac, start to finish

The host must already be in `flake.nix`, with its host file. "Adding a host"
in `README.md` describes both.

1. **Setup Assistant.** Create the account as `andreym`. It must be the first
   account, so it gets uid 501. `modules/darwin/default.nix` expects both.
   Sign in with the Apple ID, turn on FileVault and add a Touch ID finger
   here too. Leave iCloud "Desktop & Documents Folders" off, or the clone in
   step 3 ends up in iCloud Drive.
2. **Install the Xcode Command Line Tools.** Run this in Terminal and click
   Install in the dialog. Homebrew needs them.
   ```bash
   xcode-select --install
   ```
3. **Paste one command in Terminal.** It installs Determinate Nix without
   questions, clones the repo to `~/Documents/dotfiles` (the path is fixed in
   `flake.nix` as `dotfilesDir`, and the public repo needs no key over HTTPS),
   and runs `scripts/bootstrap` for the host you name:
   ```bash
   curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install --no-confirm && /nix/var/nix/profiles/default/bin/nix run nixpkgs#git -- clone https://github.com/andrey-moor/dotfiles ~/Documents/dotfiles && PATH=/nix/var/nix/profiles/default/bin:$PATH ~/Documents/dotfiles/scripts/bootstrap <host>
   ```
   Type the account password when asked. The bootstrap builds the system and
   runs the first `darwin-rebuild switch`, which sets the machine's name and
   installs Homebrew, so do not install Homebrew by hand. It warns that the
   machine's name differs from the host and goes on. If it stops with
   "Unexpected files in /etc", rename the files the way the message says and
   run the last part again, `~/Documents/dotfiles/scripts/bootstrap <host>`.

   Terminal does not need App Management for this first switch. In the locked
   sources, home-manager tests that permission only on apps already in
   `~/Applications/Home Manager Apps`, which is empty on a new Mac, and
   Homebrew asks for it only when it replaces or changes an app that is
   already installed. Every later switch replaces apps, so the terminal that
   runs `just switch` needs it, see Permissions. Unverified on a blank Mac.
4. **Log out and back in.** The login shell is now nushell. The input sources
   and keyboard shortcuts also take effect at this login (unverified on a
   blank Mac).
5. **Sign in to 1Password**, then turn on two settings under Settings,
   Developer: the SSH agent and the CLI integration. The agent serves the
   item named `GitHub Personal`.
6. **Switch the repo to SSH.**
   ```bash
   git remote set-url origin git@github.com:andrey-moor/dotfiles.git
   ```
7. **Restore the sops admin key**, on the Mac where `secrets/` is edited
   (behemoth). It is the 1Password Secure Note "sops age key (dotfiles
   admin)". Save it as `~/Library/Application Support/sops/age/keys.txt` with
   mode 600. Check it from nushell. No output means it decrypts.
   ```nu
   sops -d secrets/wayvnc.yaml | ignore
   ```
8. **Log in to FlakeHub** if the host declares the native Linux builder.
   Access is granted per account.
   ```bash
   determinate-nixd login
   ```
9. **Run `just doctor` until it shows no `todo` and no `fail`.** Each `todo`
   names the place to click. The sections below hold the detail: Manual
   installs, Sign-ins, Chrome, Permissions, Config that is not in this repo, then what
   the host's own README adds. Doctor ends with the few steps it cannot check.
   For Little Snitch, follow Little Snitch lists below.

From then on, `just switch` applies changes. Only the owner runs it.

## Test it in a VM

`scripts/vm-test run` (`just vm-test`) walks steps 2 to 4 and step 9 on a
blank Mac in a VM on behemoth, then judges the result. The Mac is the fixture
`tests/hosts/vm-test.nix`: a workstation Mac without Parallels and Mullvad,
with the image's account `admin`. The file says why each part is in or out.
The run uses the working tree as it is, uncommitted changes included.

What a pass proves: on a Mac with no Command Line Tools and no Nix, the
installer, the bootstrap and the first switch finish without a person. After
a new login the shell, host name, casks, formulae, fonts, defaults, launchd
agents and home-manager links are what the config says.

What it cannot prove:

- App Store apps. A VM has no Apple ID, so the app tables stay `todo`.
- Sign-ins, extension approvals, privacy permissions and the Chrome profile.
  Doctor lists them as `todo`, and the VM cannot clear them.
- Touch ID, FileVault and real hardware such as displays, cameras and
  keyboards.
- Gatekeeper prompts. The vendor's image turns Gatekeeper off.
- Setup Assistant (step 1). The image was set up by the vendor, with
  auto-login on.
- Steps 5 to 8, which all need a person or a secret.

### How to run it

```bash
scripts/vm-test status        # guests, memory, disk, image, leftovers
scripts/vm-test run           # one run, the VM is deleted afterwards
scripts/vm-test run --keep    # leave the VM up to look around over ssh
scripts/vm-test clean         # delete VMs left by --keep or a crash
DRY_RUN=1 scripts/vm-test run # print the commands only
```

It refuses to start while two macOS guests already run (Apple's licence
allows two), with less than 16 GB of memory available, or with less disk
free than it needs (60 GB, 95 GB before the first image pull). It stops and
deletes only VMs named `dotfiles-vmtest-*`, and keeps the image and the base
VM `dotfiles-vmbase`. The first run builds that base VM with Packer: the
vendor's image with a 120 GB disk.

Only the copied tree crosses into the VM: the files git tracks and the
untracked files `.gitignore` allows, without `.git`. The run refuses when
`secrets/` holds a file without sops metadata or any file holds an age
secret key. The VM gets no shared folder, no clipboard and no key or agent
from this Mac. The ssh connection reads no ssh config and keeps its host key
in the run's own folder.

### What it costs

Estimates until a real run measures them:

| Resource | Amount | Basis |
|---|---|---|
| Memory | 8 GB for the VM | The vendor's image default |
| Disk | About 35 GB for the cached image, plus 35 to 50 GB per run while the VM exists | 24 GB compressed download. On behemoth the system closure is 9.4 GB, `/opt/homebrew` 3.4 GB and the cask apps 11 GB |
| Time, first run | 70 to 130 minutes, mostly downloads | The image pull, the base build and one run |
| Time, later runs | 25 to 60 minutes | One run |

### Results

Each run writes `~/Library/Logs/dotfiles-vm-test/<date-time>/`: one log per
phase, `phases.tsv` with the times, `doctor.txt`, `manifest.txt` (every file
copied in), the guest's installer log and `verdict.txt`. The run ends with a
table of phase times and PASS or FAIL. A pass means every phase finished,
doctor reports no `fail`, and its `todo` list is exactly the list in
`scripts/vm-test` (`VM_TODOS`) plus one line per app in the app tables below.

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
| 1Password | App, then the two Developer settings in step 5 |
| FlakeHub | `determinate-nixd login` |
| Tailscale | App. rocinante is reached over it. |
| GitHub CLI | `gh auth login` |
| Atuin | `atuin login`, then `atuin sync` |
| Claude Code | `claude`, then `/login` |
| Codex | `codex login`, with the ChatGPT plan. The ChatGPT app shares that login. Other providers: "Local models and the LLM gateway" in `hosts/behemoth/README.md`. |
| Google Cloud, Azure | `gcloud auth login`, `az login` |

App accounts and licences (Raycast, CleanShot, Obsidian, Craft, Fantastical, Granola,
Things, Parallels, Little Snitch, Mullvad, ChatGPT) are signed in
inside each app. CleanShot also asks for Screen Recording permission at its
first capture.

## Claude work account

On behemoth, start a work terminal session with `claude-work`. Use `claude`
or `claude -p` for personal projects. You can run both at once. Changing
directories does not switch accounts.

The work launcher sets `CLAUDE_CONFIG_DIR` to `~/.claude-work` and keeps
Anthropic profiles under `~/.claude-work/anthropic`. It ignores inherited
login and provider overrides and prints their names to stderr. Only the
work process and its children get these changes.

The work folder has its own Keychain entry, history, memory, permissions
and plugins. Nix gives it the shared skills, the `commit` command, CLAUDE.md
and a yellow WORK indicator. It leaves out the personal `kb` tools and the
`hm` plugin that provides Kagi, Obsidian and fetch. Both accounts still
have the same macOS file permissions.

### First use after the owner runs `just switch`

1. From a fresh terminal, run `claude-work auth login`. Choose your work
   Claude subscription. Check the account in the browser before approving.
2. Compare `claude-work auth status` with `claude auth status`. The first
   should show your work account and the second your personal account.
3. Start `claude-work`. Check the WORK indicator and use `/status` to verify
   the login method. The indicator identifies the configuration folder.
   It cannot tell which account you selected in the browser.
4. Set any work-specific model, permissions and hooks in the work profile.
   For missing plugins, use `claude-work plugin install <name>@<marketplace>`
   with the entries in `enabledPlugins` in `home/dev/claude.nix`.
5. `just test-claude-work` checks the launcher against dummy credentials and
   a temporary Anthropic profile.

### Desktop and session restore

Keep Claude Desktop signed into the personal account. Its local Code tab
can use settings and tools from `~/.claude`. To keep work chat open too,
visit claude.ai in a work Safari profile and choose **File > Add to Dock**.
Name the web app **Claude Work**. Open it and verify the work sign-in.
The web app has its own cookies and offers the web features of Claude.

tmux-resurrect can replay the saved `claude-work` command. If a Rex preset
or IDE saves only the underlying binary path, configure it to launch
`claude-work` explicitly. Check the account before resuming work.

Hand-installed skills such as `rex`, `redline` and `dandy-readers` stay in
the personal profile. Review a skill before adding it to the shared
`agents/skills` directory or linking it into the work profile.

## Firefox

`home/apps/firefox.nix` sets Firefox by enterprise policy. home-manager imports
the policies into the `org.mozilla.firefox` preferences domain at each switch.
home-manager writes no file in the Firefox profile, so an existing profile keeps its data.

| Area | What the policies set |
|---|---|
| Mozilla | No telemetry, studies, remote feature changes or new tab content. No Mozilla account and no Sync. |
| DNS | DNS over HTTPS off and locked. Firefox uses the system resolver, MagicDNS through the exit node. |
| Windows and data | Normal windows, history kept. Cookies and site data are cleared at quit, except for `https://kagi.com`. |
| Tracking | Strict tracking protection, Global Privacy Control, local network access blocking, two WebRTC address prefs. |
| HTTPS | HTTPS-Only mode. `localhost` and `127.0.0.1` are exempt. `http://rocinante` is allowed on port 80 only. |
| Passwords | Firefox's password manager and autofill off. 1Password does it. |
| Search | Kagi is the default engine. Search suggestions are off. |
| AI | AI features blocked. Translation stays. |
| Add-ons | uBlock Origin, 1Password and Kagi Privacy Pass, installed from addons.mozilla.org, allowed in private windows. uBlock's filter lists come from the config. |

Locked settings are greyed out in Firefox. To change one, edit the module and
run `just switch`.

Before the first switch on a Mac that already has a Firefox profile:

1. Open `about:logins`. If it lists logins, export them and import them into 1Password, because the policies block that page.
2. Quit Firefox. Copy `~/Library/Application Support/Firefox` to a dated folder.

After the switch:

1. Quit and reopen Firefox.
2. Accept the add-ons if Firefox asks.
3. Sign in to the 1Password add-on, and approve its connection to the 1Password app.
4. Sign in to Kagi once.

Then check, in Firefox:

| Where | Expected |
|---|---|
| `about:policies`, **Active** tab | Status Active, 34 policies |
| `about:policies`, **Errors** tab | Empty |
| `about:addons` | uBlock Origin, 1Password and Kagi Privacy Pass, no **Remove** button, allowed in private windows |
| `about:config` | `network.trr.mode` is 5, `browser.privatebrowsing.autostart` is false, both locked |
| `about:networking#dns` | DoH Mode 5. Sites show TRR false. |
| A word typed in the address bar | Kagi results |
| `http://127.0.0.1:8080` | Loads without an HTTPS-Only warning |
| Quit and reopen | Still signed in to Kagi. Signed out of other sites. |
| `https://mullvad.net/en/check` | Mullvad VPN in use, no DNS leak, no WebRTC leak |

`just doctor` checks the policies in the domain and reports policies the config
no longer declares, with the `defaults delete` command to clear them. Doctor
fails when a higher-ranked policy file exists. Doctor also checks that Firefox
applied the policies and that both add-ons are active.

These points stay unverified until the first switch on behemoth:

- the policy count on `about:policies`
- whether Firefox adopts the installed uBlock Origin without a reinstall
- whether Firefox asks before it enables the add-ons
- whether `http://rocinante` loads over plain HTTP

The `firefox` cask must stay declared. Its zap removes the profile when the
cask line goes, because Homebrew cleanup is set to zap.

## Chrome

The module `modules/darwin/chrome.nix` sets Chrome by enterprise policy.
Chrome on macOS treats a policy as mandatory only when a configuration profile installs it.
nix-darwin cannot install a profile, so the switch only builds it into
`/etc/dotfiles/chrome/chrome.mobileconfig`. You install it by hand. The
policies apply to every Chrome profile, the work profile included.

| Area | What the policies set |
|---|---|
| DNS | Secure DNS off. Chrome uses the system resolver, MagicDNS through the exit node. |
| Google | No URL collection, error reports, surveys, spelling service, translation, shopping, leak checks or field trials except critical fixes. Standard Safe Browsing without deep scanning. |
| Network | No prediction or preconnect. WebRTC offers only the default route's address. HTTPS-Only mode, `rocinante` allowed over plain HTTP. |
| Tracking | Third-party cookies blocked. Cookies are kept at quit. |
| Passwords | Chrome's password manager, autofill and payment queries off. 1Password does it. |
| AI | Gemini, AI Mode, writing help and the other AI features blocked. No on-device model. |
| Extensions | uBlock Origin Lite, 1Password and Kagi Privacy Pass, force-installed from the Chrome Web Store through `ExtensionSettings`. |

Sign-in and Sync are left alone, so the work profile keeps working. Chrome
ignores the default search engine and usage statistics policies on a Mac
without MDM, so both stay manual.

Before the first install, open `chrome://password-manager` in each Chrome
profile. Export any saved passwords and import them into 1Password, because
the policies turn the password manager off.

After `just switch`, and again after each change to the module:

1. Run `open /etc/dotfiles/chrome/chrome.mobileconfig`. macOS reports that the profile was downloaded.
2. Open **System Settings**, **General**, **Device Management**. Double-click **Chrome policies (dotfiles)**, click **Install** and enter the account password.
3. In Chrome, open `chrome://policy` and click **Reload policies**, or restart Chrome.
4. In each Chrome profile, open `chrome://settings/searchEngines` and make Kagi the default, with `https://kagi.com/search?q=%s`.
5. In each Chrome profile, check that **Help improve Chrome's features and performance** stays off.
6. In each Chrome profile, open uBlock Origin Lite's settings, **Filter lists**, and turn on **AdGuard URL Tracking Protection** and **Block outsider intrusion into LAN**. These match the Firefox lists. macOS did not apply them from the profile.

`chrome://policy` then lists 38 policies with source **Platform**, level
**Mandatory** and scope **Machine**. A new version of the profile replaces
the installed one, because its identifier never changes.

`just doctor` compares `/Library/Managed Preferences/com.google.Chrome.plist`
with the declared policies. Doctor reports a `todo` when the profile is
missing or older than the config.

The first install on behemoth (macOS 26.5.1, 2026-12-13) showed that macOS
applies a hand-installed device profile and adds no keys of its own. It did
not write a second domain for an extension's managed storage, so the profile
holds Chrome's domain only. The conflicts `chrome://policy` shows in the work
profile are still unchecked.

To undo, remove the profile in **System Settings**, **General**, **Device
Management** and restart Chrome. The `google-chrome` cask must stay declared.
Its zap removes every Chrome profile when the cask line goes.

## Permissions

macOS asks for these once. Privacy permissions are under System Settings,
Privacy & Security. Extensions are under System Settings, General, Login
Items & Extensions. No configuration can grant either on a Mac without device
management.

| Permission | For | Why |
|---|---|---|
| App Management | The terminal that runs `just switch` (Ghostty) | home-manager updates the Nix apps in `~/Applications/Home Manager Apps`, and Homebrew replaces apps when it upgrades a cask. Without it the switch stops with a message. The first switch does not need it, see step 3. |
| Full Disk Access | `/usr/local/bin/determinate-nixd` | The Nix daemon must be allowed to delete packages that hold an app bundle. Without it a garbage collection stops with "Operation not permitted" and leaves a broken path that only `sudo rm` clears (seen twice on behemoth on 2026-12-08). Click +, press Cmd+Shift+G, type the path, then turn the switch on. App Management does not take a plain program. The grant applies after `sudo launchctl kickstart -k system/systems.determinate.nix-daemon`. |
| Screen Sharing control | A Mac that imports `modules/darwin/remote-access.nix` | The switch loads Screen Sharing, but macOS then lets a viewer only watch: the screen stays black or input is ignored. In System Settings, General, Sharing, turn Screen Sharing off and on and enter the password. That grants screen capture and input to `com.apple.screensharing.agent` (behemoth, 2026-12-13). |
| Input Monitoring, driver extension | Karabiner-Elements | Key remapping |
| Network extension | Little Snitch, Tailscale | Each app prompts on first launch. Mullvad showed no system extension on behemoth on 2026-12-07. |
| Camera extension | OBS, Imaging Edge Webcam | Their virtual cameras. Only if you use them. On behemoth both wait for approval. |

`just doctor` checks the extensions. It checks App Management and Input
Monitoring only when the terminal has Full Disk Access, because only then can
it read the permission lists. Otherwise it prints them as `todo` to confirm by
hand.

## Little Snitch lists

`config/little-snitch/seed.lsbackup` holds the subscribed blocklists and the
rule groups, with no rules. Rules from another Mac are not carried over, on
purpose. `scripts/little-snitch` restores the seed. A restore replaces Little
Snitch's whole configuration, so the script first saves the current one to
`~/Library/Application Support/dotfiles/little-snitch/` and stops when it
holds rules made on this Mac. Do these in order:

1. **Open Little Snitch** from `/Applications` and allow its network
   extension when macOS asks, or in System Settings, General, Login Items &
   Extensions, Network Extensions. Enter the licence.
2. **Turn on Terminal access.** Little Snitch, Settings, Security: turn on
   "Allow access via Terminal". A fresh install has it off, and the CLI needs
   it.
3. **Run `just ls-seed`.** It asks for the account password, because the CLI
   runs as root. It backs up, restores the seed, waits up to a minute for the
   lists to update and prints one line per list. It exits non-zero when a list
   is missing or inactive.
4. **Check with `just ls-status`**, then or any time later. It prints each
   list, whether it is active and whether its last update worked, and the
   number of rules by origin.

`just doctor` cannot read the lists, because only root can. It prints a `skip`
line that names `just ls-status`.

To undo a seed, run the `scripts/little-snitch rollback <backup>` command it
prints. To change the lists, see `config/little-snitch/README.md`.

Tested on behemoth on 2026-12-08 with Little Snitch 7.0, by hand with the CLI:
the seed restored to the factory rules plus the Apple Apps group, with all
five lists of that day subscribed and updated. Restoring the full backup afterwards
brought every rule back. Unverified on a blank Mac: whether a restore works
before the network extension is allowed, and which dialogs the first launch
shows.

## Time Machine

The exclusions are automatic. `modules/darwin/time-machine.nix` lists the
folders every workstation leaves out, such as VM images, model files and
caches, every `.claude/worktrees` folder under `~/Documents`, and `~/scratch`.
Put throwaway work in `~/scratch`, and it stays out of the backup. A host
adds its own. Each switch excludes every declared path that
exists, with `tmutil addexclusion -p`. A folder made after a switch is left
out at the next switch. asimov, a Homebrew formula, runs once a day and
excludes dependency folders such as `node_modules` and `.venv`.
`just doctor` prints a `time machine` todo for each declared path that is not
excluded yet.

Choosing the backup disk is manual. System Settings, General, Time Machine:
add the disk and turn on **Encrypt Backup**. Store the backup password in
1Password.

## Config that is not in this repo

| What | Where it lives | How to carry it over |
|---|---|---|
| Raycast settings and extensions | Raycast's own store | Raycast Settings, Advanced, Export and Import |
| Raycast theme (needs Raycast Pro) | Raycast's own store | Raycast's manual lists no themes in the export. Cloud Sync carries them. Otherwise open the Mocha link in the README of `catppuccin/raycast` and click Add to Raycast. |
| Rex theme | Rex's preferences, in an undocumented format | Rex Settings, Themes, Import Theme: `/Applications/Ghostty.app/Contents/Resources/ghostty/themes/Catppuccin Mocha`. Then choose it as the dark theme. |
| Extra SSH hosts | `~/.ssh/extra_config` | Copy by hand. It is private, and this repo is public. |
| Codex provider config | `~/.codex/config.toml`, `~/.codex/azure.config.toml`, `~/.codex/model-catalog.json` | Copy by hand. They name a private Azure endpoint, and this repo is public. |
| Project LaunchAgents | `~/Library/LaunchAgents/com.andreym.*.plist` | Each belongs to a project, which installs it. One of them expects an npm-installed `codex` at `/opt/homebrew/bin/codex`. |
| npm global packages `gsd-pi` and `xcodebuildmcp` | `/opt/homebrew/lib/node_modules` | `npm install -g` by hand, from before Nix led on PATH. They sit in Homebrew's `node`, which no file declares. Homebrew installed it only as a dependency of `agent-browser` and `firebase-cli`. A new `npm install -g` goes to `~/.npm-global`, set in `config/nushell/env.nu`. |

Declared since 2026-12-07 and no longer by hand: the Dock's apps and folder,
input sources, keyboard shortcuts, the font, Rosetta and Remote Login. Their
values were read from behemoth. A Dock tile for an app that is not installed
yet, such as Things before the App Store step, shows a question mark until
the app arrives (unverified on a blank Mac).

### Left out on purpose

| What | Why it is not declared |
|---|---|
| Sleep and display sleep | nix-darwin's `power.sleep` sets one value for battery and power adapter alike. behemoth uses different values for each (`pmset -g custom`), so declaring would change the battery settings. |
| Time zone | macOS sets it automatically from the location. `time.timeZone` would turn that off. |
| App Store apps | See Mac App Store above. |
| App Store automatic updates | Off on behemoth (`com.apple.commerce AutoUpdate`). Not declared, because it is unclear whether that is a choice. |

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
