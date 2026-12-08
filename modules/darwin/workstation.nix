# modules/darwin/workstation.nix -- what every workstation Mac shares
#
# A workstation Mac's host file imports default.nix (every Mac) and this file,
# then adds only what belongs to the machine: its names, the
# Linux builder's size and its host roles (containers, YubiKey sharing). Every
# desktop setting, cask, formula and home-manager import here is shared by
# every workstation Mac, by owner decision.
#
# docs/new-mac.md is the runbook. It lists everything this file cannot
# declare: manual apps, sign-ins and permission prompts.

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
    ./homebrew.nix
  ];

  # macOS system preferences
  system.defaults = {
    # Dock settings
    dock = {
      show-recents = false;
      mru-spaces = false;
      tilesize = 43;
    };

    # Finder settings
    finder = {
      AppleShowAllExtensions = true;
      FXEnableExtensionChangeWarning = false;
      FXPreferredViewStyle = "Nlsv"; # list view
      QuitMenuItem = true;
      ShowPathbar = true;
      ShowStatusBar = true;
    };

    # Global settings
    NSGlobalDomain = {
      AppleInterfaceStyle = "Dark";
      AppleShowAllExtensions = true;
      InitialKeyRepeat = 15;
      KeyRepeat = 2;
      NSAutomaticCapitalizationEnabled = false;
      NSAutomaticSpellingCorrectionEnabled = false;
    };

    # Trackpad
    trackpad = {
      Clicking = true;
      TrackpadRightClick = true;
    };
  };

  # Security settings (Touch ID for sudo, including inside tmux)
  security.pam.services.sudo_local.touchIdAuth = true;
  security.pam.services.sudo_local.reattach = true;

  # LM Studio (cask below) is the model runtime of the local gateway,
  # modules/darwin/containers.nix. Ollama was removed on 2026-11-16: the
  # nixpkgs build has no MLX engine, so it was the slower of the two and
  # needed its own copy of each model.

  homebrew = {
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
      "mullvad-vpn" # its daemon breaks the Linux builder's DNS, see hosts/behemoth/README.md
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
    # Mac App Store apps are installed by hand, see docs/new-mac.md, so
    # masApps is not set. nix-homebrew's brew-bundle mas integration is
    # flaky on Apple Silicon.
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

      # Copy Nix GUI apps into ~/Applications/Home Manager Apps so Spotlight
      # and Raycast index them. Symlinks (linkApps, the default below state
      # version 25.11) are not indexed. The terminal that runs `just switch`
      # needs App Management permission, see docs/new-mac.md.
      targets.darwin.copyApps.enable = true;
      targets.darwin.linkApps.enable = false;

      # Canonical fleet-wide dotfiles path (spec §4): the repo lives in
      # ~/Documents/dotfiles here; Linux hosts already have it at ~/dotfiles.
      home.file."dotfiles".source = config.lib.file.mkOutOfStoreSymlink dotfilesDir;

      # Common packages (not tied to specific modules)
      home.packages = with pkgs; [
        # goose-cli  # AI coding agent — BLOCKED: nixpkgs v1.23.2 broken, upstream flake broken (block/goose#8514)
        qemu # VM emulation (qemu-img, qemu-system-*)
        (ghidra.withExtensions (_exts: [ ghidra-extensions.ghydramcp ])) # RE toolkit with MCP bridge
        sops # the Mac that holds the admin age key is where secrets/ is edited
      ];

      # The admin age key sits where sops looks on macOS by default. Because
      # XDG_CONFIG_HOME is set here, sops would look under ~/.config instead
      # and fail to decrypt, so the path is stated.
      home.sessionVariables.SOPS_AGE_KEY_FILE = "${config.home.homeDirectory}/Library/Application Support/sops/age/keys.txt";

      # Settings for the parameterized modules
      modules.dev.claude.obsidianVault = "${config.home.homeDirectory}/Library/Mobile Documents/iCloud~md~obsidian/Documents";
    };
}
