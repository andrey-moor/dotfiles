{
  description = "General Purpose Configuration for macOS and NixOS";

  inputs = {
    # Core dependencies
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-main.url = "github:nixos/nixpkgs/master";

    # Essential modules
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # rocinante's NixOS host: its disk layout (hosts/rocinante/disko.nix),
    # Secure Boot (hosts/rocinante/secureboot.nix) and the Framework Desktop
    # profile (hosts/rocinante/hardware.nix).
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Platform support
    darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Determinate's nix-darwin module: manages nix.custom.conf and
    # determinate-nixd's config, and runs the Linux builder VM. The flakehub
    # URL is the vendor's documented form and resolves the 3.x range on update.
    # It keeps its own nixpkgs: it ships vendor-built Nix and determinate-nixd,
    # tested against the vendor's pins.
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/3";
    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };

    # Additional inputs
    nixgl = {
      url = "github:nix-community/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    claude-code-nix = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    copilot-cli-flake = {
      url = "github:scarisey/copilot-cli-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # goose.url = "github:block/goose";  # BLOCKED: upstream flake broken (issue #8514 — missing cargo outputHashes)

    # Nix User Repository for Firefox addons
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      darwin,
      home-manager,
      sops-nix,
      nur,
      ...
    }:
    let
      inherit (nixpkgs) lib;

      # x86_64-darwin is out: nixpkgs 26.11 dropped it, and importing nixpkgs
      # for it throws (which would fail `nix flake check --all-systems`).
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = lib.genAttrs systems;

      mkPkgs =
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [
            (import ./overlays)
            # nixpkgs master as pkgs.main (packages that land there first)
            (_final: _prev: {
              main = import inputs.nixpkgs-main {
                inherit system;
                config.allowUnfree = true;
              };
            })
            nur.overlays.default
          ];
        };

      # The one user on every host. Modules get it as the `user` argument.
      user = "andreym";

      # Home-manager modules loaded on every host, before the host's own imports.
      homeBase = [
        ./home
        sops-nix.homeManagerModules.sops
      ];

      # NixOS: home-manager as a NixOS module, with homeBase, and sops-nix.
      # nixosConfigurations.rocinante and its VM test load the same modules,
      # with nixosArgs as specialArgs.
      nixosArgs = {
        inherit inputs user;
        dotfilesDir = "/home/${user}/dotfiles";
      };
      nixosBase = [
        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.backupFileExtension = "backup";
          home-manager.extraSpecialArgs = nixosArgs;
          home-manager.sharedModules = homeBase;
        }
        sops-nix.nixosModules.sops
      ];

      # Macs: nix-darwin with home-manager as a darwin module.
      mkDarwin =
        let
          system = "aarch64-darwin";
          pkgs = mkPkgs system;
          dotfilesDir = "/Users/${user}/Documents/dotfiles";
        in
        hostModule:
        darwin.lib.darwinSystem {
          inherit system;
          specialArgs = { inherit inputs user dotfilesDir; };
          modules = [
            { nixpkgs.pkgs = lib.mkDefault pkgs; }
            home-manager.darwinModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.extraSpecialArgs = { inherit inputs user dotfilesDir; };
              home-manager.sharedModules = homeBase;
            }
            inputs.determinate.darwinModules.default
            inputs.nix-homebrew.darwinModules.nix-homebrew
            hostModule
          ];
        };

      # Evaluation-only Macs in tests/hosts, built like a real host. The checks
      # evaluate them and nobody installs them. They stay out of
      # darwinConfigurations, so scripts/host never offers them as a host.
      fixtures = {
        newmac = mkDarwin ./tests/hosts/newmac.nix;
        server = mkDarwin ./tests/hosts/server.nix;
      };
    in
    {
      # A new Mac is one line here plus its hosts/<name>/default.nix.
      darwinConfigurations = {
        behemoth = mkDarwin ./hosts/behemoth;
      };

      # x86_64 Arch Linux workstation (standalone home-manager)
      homeConfigurations.rocinante =
        let
          homeDirectory = "/home/${user}";
          dotfilesDir = "${homeDirectory}/dotfiles";
        in
        home-manager.lib.homeManagerConfiguration {
          pkgs = mkPkgs "x86_64-linux";

          extraSpecialArgs = { inherit inputs user dotfilesDir; };

          modules = [
            {
              home.username = user;
              home.homeDirectory = homeDirectory;
            }
          ]
          ++ homeBase
          ++ [ ./hosts/rocinante/arch.nix ];
        };

      # The same machine after its re-image: x86_64 NixOS
      # (hosts/rocinante/README.md). Until then the Arch block above is what
      # runs there, and scripts/host picks between the two.
      nixosConfigurations.rocinante = nixpkgs.lib.nixosSystem {
        specialArgs = nixosArgs;
        modules = [
          { nixpkgs.pkgs = lib.mkDefault (mkPkgs "x86_64-linux"); }
        ]
        ++ nixosBase
        ++ [ ./hosts/rocinante ];
      };

      formatter = forAllSystems (system: (mkPkgs system).nixfmt);

      devShells = forAllSystems (system: {
        default = import ./shell.nix { pkgs = mkPkgs system; };
      });

      # The first four throw while they are evaluated, so CI's
      # `nix flake check --no-build` runs them without building anything.
      # The rocinante VM tests boot x86_64 NixOS under KVM. They exist for
      # that system only, and CI builds them in their own jobs.
      checks = forAllSystems (
        system:
        let
          pkgs = mkPkgs system;
          inherit (inputs) self;
        in
        {
          theme = pkgs.writeText "theme-test" (import ./tests/theme.nix { inherit pkgs; });
          imports = pkgs.writeText "imports-test" (
            import ./tests/imports.nix {
              inherit lib self user;
              # modules/darwin/server.nix has no real host yet. The server
              # fixture imports it, so it counts as imported.
              fixtures = lib.attrValues fixtures;
            }
          );
          hostnames = pkgs.writeText "hostnames-test" (import ./tests/hostnames.nix { inherit lib self; });
          fixtures = pkgs.writeText "fixtures-test" (
            import ./tests/fixtures.nix { inherit lib self fixtures; }
          );
        }
        // lib.optionalAttrs (system == "x86_64-linux") {
          rocinante-desktop = pkgs.testers.runNixOSTest (
            import ./tests/rocinante-desktop.nix { inherit pkgs nixosArgs nixosBase; }
          );
          rocinante-unlock = pkgs.testers.runNixOSTest (
            import ./tests/rocinante-unlock.nix { hostConfig = self.nixosConfigurations.rocinante.config; }
          );
        }
      );
    };
}
