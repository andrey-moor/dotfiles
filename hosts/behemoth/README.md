# Behemoth

The main workstation Mac (aarch64-darwin), managed by nix-darwin and
home-manager. `docs/new-mac.md` is the runbook for any workstation Mac. This
file lists only what differs here: the host roles in
`hosts/behemoth/default.nix` (containers with the LLM gateway, the YubiKey lent
to rocinante) and the native Linux builder.

## What differs from the runbook

- **Bootstrap:** the host name in step 3 is `behemoth`.
- **sops admin key:** this is the Mac where `secrets/` is edited, so step 7
  applies.
- **FlakeHub:** the host declares the native Linux builder, so step 8 applies.
- **Remote Login:** declared in `hosts/behemoth/default.nix`, keys only, with
  the personal 1Password key.
- **Remote access:** `modules/darwin/remote-access.nix` turns on Screen
  Sharing, keeps the Mac awake on power and stops automatic macOS installs,
  so an iPad can use it over Tailscale while it stays home. Leave the lid
  open. After a restart, FileVault waits before Tailscale starts: from
  rocinante, ssh to behemoth's home network address and type the password
  (macOS 26 unlocks FileVault over ssh). `.local` names may not resolve
  then, so the router reserves that address.
- **OrbStack:** open it once to finish its own setup. Turn on its Kubernetes
  in OrbStack's settings. `orbctl config show` prints `k8s.enable: true` when
  it is on.
- **LM Studio:** open it once before the first login that should start its
  server, see "Local models and the LLM gateway" below.
- **Splashtop Business:** a cask only this Mac has, declared in
  `hosts/behemoth/default.nix`. Sign in inside the app. It asks for
  Accessibility and Screen Recording at the first session. The Streamer, which
  lets others connect in, is not installed.
- **OpenVPN Connect:** a cask only this Mac has, declared next to Splashtop.
  Import the profile (`.ovpn` file or server URL) inside the app and approve
  what macOS asks at the first connection.

## Lending the YubiKey to rocinante

rocinante has no YubiKey of its own. Sign-ins there that ask for one use this Mac's key. The key stays
plugged into this Mac and travels over VirtualHere.

```bash
just yubikey          # start sharing, attach the key on rocinante
just yubikey-status   # show both ends
just yubikey-back     # release the key, stop sharing
```

While the key is lent, this Mac cannot use it. That includes 1Password.

How it is built:

- `modules/darwin/yubikey-share.nix` declares the VirtualHere server as a root
  launchd daemon. It is stopped by default and shares YubiKeys only.
- `scripts/yubikey` starts the daemon with `sudo` (Touch ID), then drives the
  client on rocinante over ssh.
- On rocinante the client is one binary, `vhclientx86_64`. `packages/vhclient`
  pins it and `home/linux/vhclient.nix` installs it into `~/.nix-profile/bin`.
  The script starts it as a transient systemd unit.

Three things to know:

- **Do not open the VirtualHere app by hand.** Started that way it runs as your
  user, cannot take the key from macOS, and shares every USB device. The
  script stops such a server and starts the launchd one.
- **A `just switch` can end a lend.** When the daemon's definition changed,
  activation reloads it, and rocinante loses the key. Run `just yubikey`
  again.
- **The server has no password.** The free edition cannot bind to one interface
  or check who connects. While sharing is on, anyone who can reach TCP 7575 on
  this Mac can take the key. That is why the daemon is off by default. Run
  `just yubikey-back` when you are done.

Logs: `/var/log/vhusbd.log` here, `journalctl -u vhclient` on rocinante.

## Opening rocinante's desktop

rocinante's wayvnc listens on its own loopback only, so the connection goes
through an ssh tunnel. One command opens the tunnel and the viewer:

```bash
just vnc            # tunnel, then TigerVNC on 127.0.0.1:5901
just vnc status     # tunnel, server and lock state
just vnc unlock     # unlock the remote screen without its password
just vnc down       # close the tunnel
```

`scripts/vnc` reads the password from the sops secret `wayvnc-rocinante` and
hands it to the viewer through its environment. It is not printed, not on a
command line and not on the clipboard. The tunnel is its own ssh connection
with a control socket under `~/Library/Caches/dotfiles`, so `down` and
`status` find it.

`unlock` asks the remote hyprlock to let go. Anyone who can ssh to rocinante
as you can do that already. It is a separate command so it never happens by
accident.

The tunnel ends when this Mac sleeps or the connection drops. Run `just vnc`
again.

## Local models and the LLM gateway

One gateway, Bifrost, sits in front of every model provider. Codex and other
tools talk to it with one key. It runs in a container. The model server cannot:
no container on macOS can use the Apple GPU, so LM Studio runs on the host.

```
Codex --profile local ──► Bifrost (container, :8080) ──► LM Studio (host, :1234)
                                   ├──► OpenRouter, OpenAI
                                   ├──► Anthropic, personal key
                                   ├──► Anthropic, work key
                                   └──► Azure OpenAI
```

| Piece | Where it is declared |
|---|---|
| Containers | `config/containers/compose.yaml`, images pinned by tag and digest |
| Gateway config | `config/containers/bifrost/config.json` |
| Secret references | `config/containers/gateway.env.tpl`, `op://` pointers only |
| The agent that applies it, and LM Studio's server | `modules/darwin/containers.nix` |
| The role's names: agent, secrets file, log | `config/containers/names.json` |
| Codex profiles, imported by the role | `home/dev/codex-gateway.nix` |

The role is not tied to this Mac. Its launchd agent is
`org.nixos.containers`, the secrets file is
`~/.config/containers-role/gateway.env`, the log is
`~/Library/Logs/containers.log` and the Compose project is `containers`. The
names `llm-gateway-behemoth` (the 1Password item) and `vk-behemoth` (the
gateway's virtual key) are labels only and stay as they are.

### First setup, and after changing a key

1. Paste the provider keys into the 1Password item `llm-gateway-behemoth`,
   vault Private. A provider with an empty key just does not work.
2. `just gateway-secrets` renders them to
   `~/.config/containers-role/gateway.env`, readable by you only.
3. `just gateway-up` applies the Compose file. `just gateway-status` checks it.

### Moving to the role's names

Until December 2026 the role used names with `behemoth` in them: the agent
`org.nixos.behemoth-containers`, the folder `~/.config/behemoth-containers`,
the log `~/Library/Logs/behemoth-containers.log` and the Compose project
`behemoth`. Do this once on behemoth, at the Mac, after the change is merged.
1Password asks for approval in step 2.

The gateway's database is the Docker volume `behemoth_bifrost-data`.
`compose.yaml` names it explicitly, so the new project uses the same volume.
It is the only volume. The project's network `behemoth_default` holds no data
and is replaced by `containers_default`.

`$docker` below is `/Applications/OrbStack.app/Contents/MacOS/xbin/docker`.

1. `git pull`, then `just switch`. The switch loads `org.nixos.containers`
   first. It finds no secrets file, writes that to
   `~/Library/Logs/containers.log` and exits. Then the switch unloads and
   deletes `org.nixos.behemoth-containers`. The old containers keep running,
   so the gateway still answers. The Codex gateway profiles fail to log in
   until step 2, because they read the new secrets file.
2. `just gateway-secrets`. It writes `~/.config/containers-role/gateway.env`.
3. `$docker compose -p behemoth down`. This stops the old gateway and removes
   its container and network. It keeps the volume. Never add `-v`. The old
   gateway must stop first, because both projects publish port 8080.
4. `just gateway-up`, then `just gateway-logs`. Expect one warning: volume
   `behemoth_bifrost-data` already exists but was created for project
   `behemoth` (expected `containers`). It is harmless.
5. `just gateway-status`. It should show `containers-bifrost-1` as healthy,
   `/health: 200` and `LM Studio server: 200`. `$docker compose ls` lists
   `containers` and no `behemoth`. `$docker volume ls` still lists
   `behemoth_bifrost-data` and no `containers_bifrost-data`.
6. One real request: `codex --profile local`.
7. Remove what is left: `rm -r ~/.config/behemoth-containers` and
   `rm ~/Library/Logs/behemoth-containers.log`.
8. `just doctor`. It shows the agent `org.nixos.containers` as loaded,
   `gateway-secrets` as ok and `leftovers: nothing is left from the old names`.
   Each leftover it still finds is a `todo` line with the command to run.

To go back before step 7: `$docker compose -p containers down`, check out
the commit before the change, `just switch`. The old agent then starts the
old project with the old secrets file.

Once behemoth has moved, delete the `old` entry in `names.json`. Only
`scripts/doctor` reads it.

On a new Mac, open LM Studio once before the first login that should start
its server. `~/.lmstudio/bin/lms` does not exist until then.

### Using it

```bash
codex --profile local          # Qwen3.8-27B on this Mac
codex --profile openrouter     # hosted open-weight models
codex --profile claude         # Claude, personal API key
codex --profile claude-work    # Claude, work API key
codex --profile openai-api     # OpenAI API key, billed per token
codex --profile azure          # the work Azure deployment, direct
codex                          # your ChatGPT plan, direct
```

Two routes do not use the gateway:

- **Plain `codex` and the ChatGPT app** use the plan login from `codex login`.
  A plan login works only with OpenAI directly. The `openai-api` profile is
  for an API key and can stay unused.
- **`codex --profile azure`** is written by hand in `~/.codex`, because the
  endpoint is private. `azure.config.toml` picks the provider and the model.
  The provider block in `config.toml` gets its key from 1Password when Codex
  starts, so no key sits in a file or in the shell:

  ```toml
  [model_providers.azure.auth]
  command = "/etc/profiles/per-user/andreym/bin/op"
  args = ["read", "--no-newline", "op://Private/llm-gateway-behemoth/providers/azure-openai-key"]
  refresh_interval_ms = 0
  ```

Add `-m provider/model` for another model. Changing provider needs a new
session. A Claude subscription cannot be used here: Anthropic allows that
login only in Claude Code. The `claude` profiles use API keys.

### Adding a local model

Download it in LM Studio, or with `lms get`. Nothing else: LM Studio serves
every downloaded model by name and loads it on first request, and the gateway
passes any `lmstudio/<name>` through. LM Studio loads a model with its largest
context by default. Set a per-model default in LM Studio if memory gets tight.

### What is and is not pinned

| Thing | Pinned? | Updated by |
|---|---|---|
| Bifrost image | Yes, tag and digest | Renovate, one pull request a week, releases at least 7 days old, never merged automatically |
| Codex | Yes, `flake.lock` | The weekly lock pull request |
| LM Studio | No. The app updates itself. | Itself |
| Model files | No | You, in LM Studio |

Read Bifrost's release notes before merging its update. It releases every
few days, has shipped regressions in patch releases, and does not label
breaking changes. After the merge: `just switch`, then one real request,
`codex --profile local`.

### Known limits, measured on 2026-11-16

- Codex through Bifrost to LM Studio keeps Codex's file-edit tool and the
  prompt cache. The same task took about three minutes with or without the
  gateway.
- Bifrost's built-in Ollama provider translates between API styles and loses
  the edit tool. That is why LM Studio is set up as a generic provider.
- The gateway needs its small database for keys to be enforced. The config
  file still wins at every start (`source_of_truth`).
- It listens on this Mac and on the tailnet, never on the LAN, and refuses
  requests without the key. Prompt logging is off.
- The dashboard at port 8080 loads but can do nothing. No admin account and
  no setup token are configured, so Bifrost refuses every management request.
  All settings come from `config.json`. CI checks that this stays so.
- With Tailscale off at login, the gateway serves this Mac only. Run
  `just gateway-up` once Tailscale is connected.
- Bifrost cannot hand Codex its model list in Codex's format, so Codex warns
  "Model metadata not found" for a gateway model. The `local` and `openrouter`
  profiles avoid that with a catalog file that `home/dev/codex-gateway.nix`
  builds from the model data Codex ships. `/model` in those two profiles lists
  only the models in that file. Add a model there to see it.
- The `claude`, `claude-work` and `openai-api` profiles have no catalog entry
  and still warn. They are untested: those keys are empty.
- Bifrost pull request 10096 would serve a catalog from the gateway. Its build
  of 2026-11-19 replaces Codex's system prompt with one sentence and gives no
  context size for local models. Do not use it as it is.
- Claude Code against a local model must use the provider `lmstudio-chat`, as
  in `lmstudio-chat/qwen/qwen3.8-27b`. Through `lmstudio`, every tool call
  arrives empty and no file is written: LM Studio streams tool arguments in a
  form Bifrost drops on that route. Codex keeps using `lmstudio`.
- Both local providers wait 900 seconds for the next piece of a stream. The
  default of 60 cut requests while the model read a long prompt.

The gateway choice was tested on 2026-11-19 against LiteLLM and Portkey.
LiteLLM serves Codex a correct catalog, but it needs Postgres for a scoped
key, uses about 650 MiB idle and had four actively exploited vulnerabilities
in 2026. Portkey's open-source gateway checks no key at all.

## Apps upgraded while running

Every workstation Mac has this, so it is in `docs/new-mac.md`, "Apps upgraded
while running". `scripts/stale-apps` links here, and editing that script would
change the system derivation, so this pointer stays.

## Linux builds and Mullvad

Determinate's native Linux builder builds aarch64-linux and x86_64-linux
derivations on this Mac. Its VM gets DNS from macOS at 192.168.64.1.

The builder has no disk of its own. Its build directory lives in memory and
gets half of `determinateNixd.builder.memoryBytes`. A build that fails there
with "no space left on device" ran out of that, not out of disk. The Mac's
own disk is a separate matter: `/nix/store` is shared into the builder.

Mullvad's daemon breaks that DNS, even when the VPN is disconnected. It holds
a UDP socket on port 53, so macOS never answers the builder's UDP queries.
Builds that download anything then fail with name resolution errors. There is
no Mullvad or Determinate setting for this.

Before a Linux build, stop the daemon. Afterwards, start it again.

```bash
sudo launchctl bootout system/net.mullvad.daemon
sudo launchctl bootstrap system /Library/LaunchDaemons/net.mullvad.daemon.plist
```

Unknown: whether starting Mullvad after the builder VM is already up avoids the
problem. It was never tested to the end.
