# A menu. The logic lives in scripts/, where shellcheck lints it.
#
# Empty host means this machine, by `uname -n` (scripts/host).
# Another host: just --set host <name> <recipe>
host := ""

# Show available commands
default:
    @just --list

# Build, show which packages change, then apply (--plain: without nh)
[group('nix')]
switch *flags:
    scripts/switch {{flags}} {{quote(host)}}

# Build without applying (creates ./result symlink)
[group('nix')]
build:
    scripts/build {{quote(host)}}

# A machine without just yet runs scripts/bootstrap <host> directly.

# First switch on a machine that has Nix but not this configuration yet
[group('nix')]
bootstrap:
    scripts/bootstrap {{quote(host)}}

# Check this Mac against the config and list what is left to do
[group('nix')]
doctor:
    scripts/doctor {{quote(host)}}

# Set up the vm-test Mac from zero in a clean macOS VM and judge it (run [--keep], status, clean)
[group('nix')]
vm-test *args="run":
    scripts/vm-test {{args}}

# Update all flake inputs
[group('nix')]
update:
    nix flake update

# Update a specific input
[group('nix')]
update-input input:
    nix flake update {{input}}

# Format nix files
[group('nix')]
fmt:
    nix fmt -- $(git ls-files '*.nix')

# Check formatting + run statix/deadnix/shellcheck/actionlint (same gate as CI)
[group('nix')]
lint:
    scripts/lint

# Check flake
[group('nix')]
check:
    nix flake check

# claude-work ignores inherited API keys, tokens and provider switches (dummy values, no login)
[group('nix')]
test-claude-work:
    scripts/test-claude-work

# Pure theme-library checks (no build)
[group('nix')]
test-theme:
    nix eval --raw --impure --expr '(builtins.getFlake "git+file://{{justfile_directory()}}").checks.${builtins.currentSystem}.theme.text'

# Show flake info
[group('nix')]
info:
    nix flake show

# Delete every old generation and collect garbage (removes the rollback)
[group('maintenance')]
clean:
    sudo nix-collect-garbage -d

# Bump copilot CLI pin to the latest @github/copilot release on npm
[group('maintenance')]
bump-copilot:
    scripts/bump-copilot

# Lend this Mac's YubiKey to a Linux host over VirtualHere (hosts/behemoth/README.md)
[group('yubikey')]
yubikey host="rocinante":
    scripts/yubikey to {{host}}

# Take the YubiKey back and stop sharing it
[group('yubikey')]
yubikey-back host="rocinante":
    scripts/yubikey back {{host}}

# Show where the YubiKey is
[group('yubikey')]
yubikey-status host="rocinante":
    scripts/yubikey status {{host}}

# Open a Linux host's desktop through an ssh tunnel (down, status, unlock: see scripts/vnc)
[group('remote')]
vnc *args:
    scripts/vnc {{args}}

# Back up Little Snitch, then restore the list subscriptions in config/little-snitch (--replace: drop this Mac's rules)
[group('little-snitch')]
ls-seed *flags:
    scripts/little-snitch seed {{flags}}

# Show Little Snitch's subscribed lists and rule counts
[group('little-snitch')]
ls-status:
    scripts/little-snitch status

# Render the gateway's secrets from 1Password (run again after changing a key)
[group('gateway')]
gateway-secrets:
    scripts/gateway secrets

# Apply config/containers/compose.yaml as it was at the last `just switch`
[group('gateway')]
gateway-up:
    scripts/gateway up

# Show the containers and what the gateway can reach
[group('gateway')]
gateway-status:
    scripts/gateway status

# Follow the log of the agent that applies the Compose file
[group('gateway')]
gateway-logs:
    scripts/gateway logs
