# Default host: this machine's short host name (override with: just --set host myhost switch)
host := `hostname -s`

# Prints the flake output that holds the host: darwin, nixos or home.
kind := "nix eval --raw --impure --expr 'let f = builtins.getFlake (toString ./.); h = \"" + host + "\"; in if f ? darwinConfigurations.${h} then \"darwin\" else if f ? nixosConfigurations.${h} then \"nixos\" else if f ? homeConfigurations.${h} then \"home\" else throw \"flake.nix has no host named ${h}\"'"

# Stops a switch when the host's kind does not match the running system.
# darwin needs macOS, nixos and home need Linux.
platform-guard := 'case "$kind:$(uname)" in darwin:Darwin | nixos:Linux | home:Linux) ;; *) echo "' + host + ' is a $kind host and cannot be applied on $(uname)" >&2; exit 1 ;; esac'

# Show available commands
default:
    @just --list

# On a Mac without `just` yet: nix develop --command just bootstrap

# First-time setup on a machine that has Nix but not this configuration yet
bootstrap:
    #!/usr/bin/env bash
    set -euo pipefail
    kind=$({{kind}})
    {{platform-guard}}
    case "$kind" in
      darwin)
        nix build .#darwinConfigurations.{{host}}.system
        sudo ./result/sw/bin/darwin-rebuild switch --flake .#{{host}} ;;
      nixos)
        sudo nixos-rebuild switch --flake .#{{host}} ;;
      home)
        nix build .#homeConfigurations.{{host}}.activationPackage
        HOME_MANAGER_BACKUP_EXT=backup ./result/activate ;;
    esac

# Build, show which packages change, then apply
switch:
    #!/usr/bin/env bash
    set -euo pipefail
    kind=$({{kind}})
    {{platform-guard}}
    # nh is installed by this config. The plain command covers a system that
    # does not have it yet.
    case "$kind" in
      darwin)
        if command -v nh >/dev/null; then
          nh darwin switch --hostname {{host}} .
        else
          sudo darwin-rebuild switch --flake .#{{host}}
        fi ;;
      nixos)
        if command -v nh >/dev/null; then
          nh os switch --hostname {{host}} .
        else
          sudo nixos-rebuild switch --flake .#{{host}}
        fi ;;
      home)
        nix build .#homeConfigurations.{{host}}.activationPackage
        HOME_MANAGER_BACKUP_EXT=backup ./result/activate ;;
    esac

# Apply without the change summary
switch-plain:
    #!/usr/bin/env bash
    set -euo pipefail
    kind=$({{kind}})
    {{platform-guard}}
    case "$kind" in
      darwin)
        sudo darwin-rebuild switch --flake .#{{host}} ;;
      nixos)
        sudo nixos-rebuild switch --flake .#{{host}} ;;
      home)
        nix build .#homeConfigurations.{{host}}.activationPackage
        HOME_MANAGER_BACKUP_EXT=backup ./result/activate ;;
    esac

# Build without applying (creates ./result symlink)
build:
    #!/usr/bin/env bash
    set -euo pipefail
    kind=$({{kind}})
    case "$kind" in
      darwin) nix build .#darwinConfigurations.{{host}}.system ;;
      nixos) nix build .#nixosConfigurations.{{host}}.config.system.build.toplevel ;;
      home) nix build .#homeConfigurations.{{host}}.activationPackage ;;
    esac

# Update all flake inputs
update:
    nix flake update

# Update a specific input
update-input input:
    nix flake update {{input}}

# Bump copilot CLI pin to the latest @github/copilot release on npm
bump-copilot:
    scripts/bump-copilot

# Delete every old generation and collect garbage (removes the rollback)
clean:
    sudo nix-collect-garbage -d

# Remove result symlink
clean-result:
    rm -f result

# Format nix files
fmt:
    nix fmt -- $(git ls-files '*.nix')

# Check formatting + run statix/deadnix/shellcheck/actionlint (same gate as CI)
lint:
    nix fmt -- --check $(git ls-files '*.nix')
    nix run --inputs-from . nixpkgs#statix -- check .
    nix run --inputs-from . nixpkgs#deadnix -- --fail
    nix run --inputs-from . nixpkgs#shellcheck -- -S warning $(git ls-files scripts)
    nix run --inputs-from . nixpkgs#actionlint -- -ignore SC2046

# Pure theme-library checks (no build)
test-theme:
    nix eval --raw --impure --expr '(builtins.getFlake (toString ./.)).checks.${builtins.currentSystem}.theme.text'

# Check flake
check:
    nix flake check

# Show flake info
info:
    nix flake show

# Update inputs and switch. Old generations are kept, so a bad update can be
# rolled back. `just clean` removes them, and is a separate step on purpose.

# Update inputs and switch (keeps the rollback generations)
rebuild:
    just update
    just switch

# Lend this Mac's YubiKey to a Linux host over VirtualHere (hosts/behemoth/README.md)
yubikey host="rocinante":
    scripts/yubikey to {{host}}

# Take the YubiKey back and stop sharing it
yubikey-back host="rocinante":
    scripts/yubikey back {{host}}

# Show where the YubiKey is
yubikey-status host="rocinante":
    scripts/yubikey status {{host}}

# Render the gateway's secrets from 1Password (run again after changing a key)
gateway-secrets:
    mkdir -p ~/.config/behemoth-containers
    umask 077 && op inject --force -i config/containers/gateway.env.tpl -o ~/.config/behemoth-containers/gateway.env
    @echo "rendered. Apply with: just gateway-up"

# Apply config/containers/compose.yaml as it was at the last `just switch`
gateway-up:
    launchctl kickstart -k gui/$(id -u)/org.nixos.behemoth-containers
    @echo "started. Follow with: just gateway-logs"

# Show the containers and what the gateway can reach
gateway-status:
    /Applications/OrbStack.app/Contents/MacOS/xbin/docker compose -p behemoth ps
    @curl -s -m 5 -o /dev/null -w "gateway /health: %{http_code}\n" http://127.0.0.1:8080/health
    @curl -s -m 5 -o /dev/null -w "LM Studio server: %{http_code}\n" http://127.0.0.1:1234/v1/models

# Follow the log of the agent that applies the Compose file
gateway-logs:
    tail -n 40 -f ~/Library/Logs/behemoth-containers.log

# ============================================
# Linux (home-manager) hosts
# ============================================

# Build home-manager config for a Linux host (from this machine)
hm-build linux-host:
    nix build '.#homeConfigurations.{{linux-host}}.activationPackage'

# List what building rocinante's config would build or fetch (dry run, builds nothing)
rocinante-build:
    nix build '.#homeConfigurations.rocinante.activationPackage' --dry-run
