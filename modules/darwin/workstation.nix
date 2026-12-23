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
  pkgs,
  ...
}:

let
  # Named once, in flake.nix. modules/darwin/default.nix sets it as
  # system.primaryUser.
  user = config.system.primaryUser;
  inherit (config.users.users.${user}) home;

  # An input source as macOS stores it in com.apple.HIToolbox.
  keyboardLayout = id: name: {
    InputSourceKind = "Keyboard Layout";
    "KeyboardLayout ID" = id;
    "KeyboardLayout Name" = name;
  };
  inputMethod = bundle: {
    "Bundle ID" = bundle;
    InputSourceKind = "Non Keyboard Input Method";
  };
in
{
  imports = [
    ./homebrew.nix
    ./chrome.nix
    ./time-machine.nix
  ];

  # macOS system preferences. Every value below was read from behemoth on
  # 2026-12-07, so a switch there leaves the desktop as it is.
  system.defaults = {
    # Dock settings
    dock = {
      show-recents = false;
      mru-spaces = false;
      tilesize = 43;
      magnification = true;
      largesize = 39;
      # Bottom right: Quick Note, the macOS default
      wvous-br-corner = 14;
      # Written in the form the Dock itself stores: a file tile with a
      # file:// URL. Safari's real path is in the system cryptex.
      # /Applications/Safari.app is only a link to it.
      persistent-apps = [
        { file = "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/"; }
        { file = "/System/Applications/Mail.app/"; }
        { file = "/Applications/Things3.app/"; }
        { file = "/Applications/Ghostty.app/"; }
      ];
      persistent-others = [
        {
          folder = {
            path = "${home}/Downloads/";
            arrangement = "date-added";
            displayas = "stack";
            showas = "fan";
          };
        }
      ];
    };

    # Finder settings
    finder = {
      AppleShowAllExtensions = true;
      FXEnableExtensionChangeWarning = false;
      FXPreferredViewStyle = "Nlsv"; # list view
      QuitMenuItem = true;
      ShowPathbar = true;
      ShowStatusBar = true;
      NewWindowTarget = "Recents";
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

    # Desktop & Dock settings: no desktop icons or widgets, Stage Manager off
    WindowManager = {
      AppWindowGroupingBehavior = true;
      AutoHide = false;
      EnableTiledWindowMargins = false;
      HideDesktop = true;
      StageManagerHideWidgets = false;
      StandardHideDesktopIcons = true;
      StandardHideWidgets = true;
    };

    # Menu bar clock: day of week, AM/PM, date when space allows
    menuExtraClock = {
      ShowAMPM = true;
      ShowDate = 0;
      ShowDayOfWeek = true;
    };

    SoftwareUpdate.AutomaticallyInstallMacOSUpdates = true;

    CustomUserPreferences = {
      # English first, then Russian
      NSGlobalDomain.AppleLanguages = [
        "en-US"
        "ru-US"
      ];

      # Input sources: U.S. and Russian keyboards, the emoji viewer and
      # press-and-hold accents. A new Mac picks them up at the next login.
      "com.apple.HIToolbox".AppleEnabledInputSources = [
        (keyboardLayout 0 "U.S.")
        (inputMethod "com.apple.CharacterPaletteIM")
        (inputMethod "com.apple.PressAndHold")
        (keyboardLayout 19456 "Russian")
      ];

      # Keyboard shortcuts, System Settings, Keyboard. This replaces the whole
      # list, so it holds every entry behemoth has. 15 to 26 and 164 are off,
      # 60 and 61 (previous and next input source, Control-Space) are off,
      # 79 to 82 (move a space left or right) are on.
      "com.apple.symbolichotkeys".AppleSymbolicHotKeys =
        let
          off = {
            enabled = false;
          };
          on = {
            enabled = true;
          };
          offWith = parameters: {
            enabled = false;
            value = {
              type = "standard";
              inherit parameters;
            };
          };
        in
        {
          "15" = off;
          "16" = off;
          "17" = off;
          "18" = off;
          "19" = off;
          "20" = off;
          "21" = off;
          "22" = off;
          "23" = off;
          "24" = off;
          "25" = off;
          "26" = off;
          "60" = offWith [
            32
            49
            262144
          ];
          "61" = offWith [
            32
            49
            786432
          ];
          "79" = on;
          "80" = on;
          "81" = on;
          "82" = on;
          "164" = offWith [
            65535
            65535
            0
          ];
        };
    };
  };

  # The application firewall stays off. Little Snitch (cask below) filters
  # the traffic.
  networking.applicationFirewall.enable = false;

  # The font home/shell/ghostty.nix, home/dev/vscode.nix and
  # config/alacritty ask for, family "JetBrainsMono Nerd Font". nix-darwin
  # puts it in /Library/Fonts/Nix Fonts.
  fonts.packages = [ pkgs.nerd-fonts.jetbrains-mono ];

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
      "rex-app" # Rex by Superlogical, terminal multiplexer
      # Browsers
      # Do not remove this line casually either. The cask's zap deletes every
      # Chrome profile (~/Library/Application Support/Google/Chrome), the
      # work profile included. modules/darwin/chrome.nix holds the policies.
      "google-chrome"
      # Do not remove this line casually. The cask's zap deletes the profile
      # (~/Library/Application Support/Firefox) and the org.mozilla.firefox
      # preferences when the line goes, because cleanup is "zap". Back up the
      # profile first. home/apps/firefox.nix holds the policies.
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
      "slack"
      "whatsapp"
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
      "cleanshot" # CleanShot X, screen capture
      "etcher" # renamed upstream from balenaetcher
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
    # masApps is not set. Do not set it for only some apps. Once masApps
    # lists one app, the pinned Homebrew's bundle cleanup (cleanup = "zap")
    # runs `mas uninstall` on every App Store app that `mas list` shows and
    # masApps lacks (Library/Homebrew/bundle/extensions/mac_app_store.rb,
    # checked 2026-12-07). `mas list` sees only apps Spotlight has indexed,
    # and on behemoth it found 6 of the 13.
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
