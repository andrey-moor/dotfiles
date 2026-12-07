# Behemoth -- macOS workstation (nix-darwin + home-manager)
#
# Home-manager feature modules: the home/{core,dev,darwin} bundles plus
# codex-gateway, copilot, herdr and hunk, imported below in the home-manager
# user block.
#
# README.md in this directory is the new-Mac runbook. It lists everything this
# file cannot declare: manual apps, sign-ins and permission prompts.

{
  config,
  ...
}:

let
  # Named once, in flake.nix. modules/darwin/default.nix sets it as
  # system.primaryUser.
  user = config.system.primaryUser;
in
{
  imports = [
    ../../modules/darwin/default.nix
    ../../modules/darwin/containers.nix
    ../../modules/darwin/homebrew.nix
    ../../modules/darwin/yubikey-share.nix
  ];

  # Determinate Nix owns /etc/nix/nix.conf. This module turns nix-darwin's
  # Nix management off for us and manages the custom settings file and
  # determinate-nixd's config.json instead.
  determinateNix = {
    enable = true;
    # Determinate's native Linux builder (Virtualization framework). It builds
    # aarch64-linux and x86_64-linux derivations on this Mac. Access is per
    # FlakeHub account and was granted on 2026-10-07. Keep cpuCount at 1, the
    # vendor measured more CPUs as slower. The nixpkgs VM builder is not used:
    # the module allows only one of the two.
    #
    # Memory is also the builder's disk. Its build directory is a tmpfs sized
    # at half of this value, and there is no separate disk setting. At 16 GB,
    # builds had 7.8 GB of scratch space and terraform's test link failed with
    # "no space left on device" (2026-11-16). 48 GB gives 24 GB.
    determinateNixd.builder = {
      state = "enabled";
      memoryBytes = 48 * 1024 * 1024 * 1024;
    };
  };

  networking.hostName = "behemoth";
  networking.computerName = "Behemoth";

  # Containers and the local model server: modules/darwin/containers.nix and
  # config/containers/compose.yaml. LM Studio (cask below) is the model
  # runtime. Ollama was removed on 2026-11-16: the nixpkgs build has no MLX
  # engine, so it was the slower of the two and needed its own copy of each
  # model.

  modules.darwin.homebrew = {
    casks = [
      # Development
      "ghostty"
      "grok-build-app" # Cursor, renamed upstream in 2026-12
      # Browsers
      "google-chrome"
      "firefox"
      # Productivity
      "1password"
      "raycast"
      "craft"
      "fantastical"
      "granola"
      "ia-presenter"
      "libreoffice" # word-docs skill previews
      "obsidian"
      # AI/ML
      "chatgpt" # includes the Codex desktop app since 2026-07
      "claude"
      "lm-studio"
      # System
      "betterdisplay"
      "karabiner-elements"
      "parallels"
      "little-snitch"
      "mullvad-vpn" # its daemon breaks the Linux builder's DNS, see README.md
      "tailscale-app"
      # Design
      "figma"
      "monodraw"
      # Media
      "obs"
      "imaging-edge"
      # Cloud CLIs. Homebrew moved azure-cli and vercel-cli from formulae to
      # casks in 2026-10. The vercel cask replaces the vercel-cli formula.
      "azure-cli"
      "gcloud-cli" # renamed upstream from google-cloud-sdk
      "vercel"
      # Utilities
      "balenaetcher"
      "tigervnc" # renamed upstream from tigervnc-viewer
    ];
    brews = [
      # CLI tools better via Homebrew
      "agent-browser"
      "openssh" # FIDO2/Yubikey SSH support (macOS default lacks it)
      "firebase-cli"
      "supabase"
    ];
    # Mac App Store apps are installed by hand, see README.md.
    # nix-homebrew's brew-bundle mas integration is flaky on Apple Silicon.
    masApps = { };
  };

  # Home-manager user configuration
  home-manager.users.${user} =
    {
      config,
      pkgs,
      dotfilesDir,
      ...
    }:
    {
      imports = [
        ../../home/core.nix
        ../../home/dev.nix
        ../../home/darwin.nix
        ../../home/dev/codex-gateway.nix
        ../../home/dev/copilot.nix
        ../../home/dev/herdr.nix
        ../../home/dev/hunk.nix
      ];

      # home.stateVersion comes from home/default.nix. Username and home
      # directory come from users.users (home-manager's nix-darwin module).
      home.enableNixpkgsReleaseCheck = false; # Using pkgs.main for some packages

      # Copy Nix GUI apps into ~/Applications/Home Manager Apps so Spotlight
      # and Raycast index them. Symlinks (linkApps, the default below state
      # version 25.11) are not indexed. The terminal that runs `just switch`
      # needs App Management permission, see README.md.
      targets.darwin.copyApps.enable = true;
      targets.darwin.linkApps.enable = false;

      # Canonical fleet-wide dotfiles path (spec §4): the repo lives in
      # ~/Documents/dotfiles here; Linux hosts already have it at ~/dotfiles.
      home.file."dotfiles".source = config.lib.file.mkOutOfStoreSymlink dotfilesDir;

      # Common packages (not tied to specific modules)
      home.packages = with pkgs; [
        uv # Python package runner (uvx)
        nodejs # Node.js runtime (npx)
        # goose-cli  # AI coding agent — BLOCKED: nixpkgs v1.23.2 broken, upstream flake broken (block/goose#8514)
        qemu # VM emulation (qemu-img, qemu-system-*)
        (ghidra.withExtensions (_exts: [ ghidra-extensions.ghydramcp ])) # RE toolkit with MCP bridge
        sops # this Mac holds the admin age key and is where secrets/ is edited
      ];

      # The admin age key sits where sops looks on macOS by default. Because
      # XDG_CONFIG_HOME is set here, sops would look under ~/.config instead
      # and fail to decrypt, so the path is stated.
      home.sessionVariables.SOPS_AGE_KEY_FILE = "${config.home.homeDirectory}/Library/Application Support/sops/age/keys.txt";

      # Settings for the parameterized modules
      modules.dev.claude.obsidianVault = "${config.home.homeDirectory}/Library/Mobile Documents/iCloud~md~obsidian/Documents";
    };
}
