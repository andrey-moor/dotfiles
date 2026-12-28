# home/dev/claude.nix -- Claude Code CLI + agent-stack wiring
#
# Authored content (AGENTS.md, skills, commands) lives in <dotfiles>/agents/
# and is fanned out as out-of-store symlinks: edits in the repo are live
# immediately, no rebuild needed. settings.json is a shared read/write file:
# a declared subset is merged in at activation time, everything else in it
# (model, permissions, tui, autoMode, ...) is app-owned and never touched.
#
# LANDMINE: never set `programs.claude-code.settings` or `.marketplaces`, and
# never declare a disabled MCP server — any of the three makes home-manager
# replace ~/.claude/settings.json with a READ-ONLY store symlink (write
# condition in the HM module: settings != {} || marketplaces != {} ||
# disabledMcpServerNames != []).
#
# Work account: when `modules.dev.claude.workConfigDir` is set, a
# `claude-work` command runs the same Claude Code with CLAUDE_CONFIG_DIR set
# to that folder. Its login (a separate Keychain entry), history, memory,
# permissions and plugins stay apart from ~/.claude. Bare `claude`, headless
# `claude -p` and Claude Desktop keep using ~/.claude unchanged. The folder
# gets the shared skills, commands, CLAUDE.md and the declared settings, but
# not the `hm` plugin (Kagi, Obsidian, fetch MCP servers) and not the
# skills and commands that read the personal Obsidian vault.

{
  lib,
  dotfilesDir,
  config,
  pkgs,
  inputs,
  ...
}:

with lib;
let
  cfg = config.modules.dev.claude;

  # Out-of-store symlink into the live repo working copy (spec §4).
  mkAgentsLink = subpath: config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/agents/${subpath}";

  # Names are enumerated from the flake's store copy of agents/; the symlink
  # targets point at the working tree via dotfilesDir.
  skillNames = attrNames (
    filterAttrs (_: type: type == "directory") (builtins.readDir ../../agents/skills)
  );
  commandNames = attrNames (builtins.readDir ../../agents/commands);

  # Declared subset of ~/.claude/settings.json, merged at activation time.
  declaredSettings = {
    alwaysThinkingEnabled = true;
    effortLevel = "high";
    env = {
      # Force full path: bare "bash" propagates to SHELL=bash in subprocess
      # envs, which breaks OpenSSH 10.2 Match exec clauses that resolve $SHELL
      # via execvp (no PATH lookup). /usr/bin/bash does not exist on macOS or
      # NixOS, so point at the Nix store bash.
      CLAUDE_CODE_SHELL = "${pkgs.bash}/bin/bash";
      # The package comes from flake.lock. Without this Claude Code installs
      # a second, self-updating copy into ~/.local/bin.
      DISABLE_AUTOUPDATER = "1";
    };
    # Authoritative plugin set — ad-hoc installs revert on switch.
    # ralph-loop@local is intentionally unmanaged (not listed here).
    enabledPlugins = {
      "superpowers@claude-plugins-official" = true;
      "frontend-design@claude-plugins-official" = true;
      "code-review@claude-plugins-official" = true;
      "skill-creator@claude-plugins-official" = true;
      "context7@claude-plugins-official" = true;
      "document-skills@anthropic-agent-skills" = true;
      "example-skills@anthropic-agent-skills" = true;
      "agent-browser@agent-browser" = true;
      "diagram-design@diagram-design" = true;
    };
    extraKnownMarketplaces = {
      claude-plugins-official.source = {
        source = "github";
        repo = "anthropics/claude-plugins-official";
      };
      anthropic-agent-skills.source = {
        source = "github";
        repo = "anthropics/skills";
      };
      agent-browser.source = {
        source = "github";
        repo = "vercel-labs/agent-browser";
      };
      diagram-design.source = {
        source = "github";
        repo = "cathrynlavery/diagram-design";
      };
    };
  };

  declaredSettingsFile = pkgs.writeText "claude-declared-settings.json" (
    builtins.toJSON declaredSettings
  );

  # Skills and commands that read the personal Obsidian vault.
  personalOnly = [ "kb" ];
  workSkillNames = filter (name: !(elem name personalOnly)) skillNames;
  workCommandNames = filter (name: !(elem name personalOnly)) commandNames;

  workDirAbs = "${config.home.homeDirectory}/${cfg.workConfigDir}";

  # A status line on every work session, so the account is visible.
  workStatusLine = pkgs.writeShellScript "claude-work-statusline" ''
    model="$(${pkgs.jq}/bin/jq -r '.model.display_name // empty' 2>/dev/null || true)"
    printf '\033[30;43m WORK \033[0m %s' "$model"
  '';

  # The work folder gets the same declared subset plus the status line.
  workDeclaredSettingsFile = pkgs.writeText "claude-work-declared-settings.json" (
    builtins.toJSON (
      declaredSettings
      // {
        statusLine = {
          type = "command";
          command = "${workStatusLine}";
          padding = 0;
        };
      }
    )
  );

  # Inherited credentials, endpoints and providers that would win over the
  # work login. A personal ANTHROPIC_API_KEY would otherwise make a work
  # session bill the personal key. claude-work removes them and says so.
  # Anthropic profiles (~/.config/anthropic, such as a Console or federation
  # sign-in) also outrank /login, so ANTHROPIC_CONFIG_DIR moves into the work
  # folder.
  workStrippedEnv = [
    "ANTHROPIC_API_KEY"
    "ANTHROPIC_AUTH_TOKEN"
    "CLAUDE_CODE_OAUTH_TOKEN"
    "ANTHROPIC_BASE_URL"
    "ANTHROPIC_CUSTOM_HEADERS"
    "CLAUDE_CODE_USE_BEDROCK"
    "CLAUDE_CODE_USE_VERTEX"
    "CLAUDE_CODE_USE_FOUNDRY"
    "ANTHROPIC_BEDROCK_BASE_URL"
    "ANTHROPIC_VERTEX_BASE_URL"
    "ANTHROPIC_VERTEX_PROJECT_ID"
    "ANTHROPIC_FOUNDRY_API_KEY"
    "ANTHROPIC_FOUNDRY_BASE_URL"
    "ANTHROPIC_FOUNDRY_RESOURCE"
    "AWS_BEARER_TOKEN_BEDROCK"
    "ANTHROPIC_PROFILE"
    "ANTHROPIC_FEDERATION_RULE_ID"
    "ANTHROPIC_ORGANIZATION_ID"
    "ANTHROPIC_IDENTITY_TOKEN_FILE"
    "ANTHROPIC_CONFIG_DIR"
  ];

  # The unwrapped package: finalPackage may add --plugin-dir for the `hm`
  # plugin, which must not reach work sessions. `exec -a` sets argv[0], so
  # ps and tmux-resurrect see `claude-work` and a restored pane runs this
  # command again instead of falling back to the personal `claude`.
  # CLAUDE_CONFIG_DIR is set even when the caller already set it.
  claudeWork = pkgs.writeShellScriptBin "claude-work" ''
    for name in ${concatStringsSep " " workStrippedEnv}; do
      if [ -n "''${!name+x}" ]; then
        printf 'claude-work: ignoring %s from the environment\n' "$name" >&2
        unset "$name"
      fi
    done
    export CLAUDE_CONFIG_DIR=${escapeShellArg workDirAbs}
    export ANTHROPIC_CONFIG_DIR="$CLAUDE_CONFIG_DIR/anthropic"
    exec -a claude-work ${config.programs.claude-code.package}/bin/claude "$@"
  '';

  # Merge semantics (ports the retired chezmoi modify_settings.json):
  #   - alwaysThinkingEnabled, effortLevel, statusLine (work only): overwrite
  #   - env: key-level additive (existing keys kept, declared keys enforced)
  #   - enabledPlugins, extraKnownMarketplaces: authoritative replace
  #   - all other keys: preserved verbatim
  settingsMergeScript = pkgs.writeShellScript "claude-settings-merge" ''
    set -euo pipefail

    settings="$1"
    declared="$2"

    mkdir -p "$(dirname "$settings")"
    [ -e "$settings" ] || printf '{}\n' > "$settings"

    tmp="$(mktemp "$settings.XXXXXX")"
    trap 'rm -f "$tmp"' EXIT

    ${pkgs.jq}/bin/jq --slurpfile declared "$declared" '
      $declared[0] as $decl
      | . + $decl + { env: ((.env // {}) + $decl.env) }
    ' "$settings" > "$tmp"

    mv "$tmp" "$settings"
  '';
in
{
  options.modules.dev.claude = {
    obsidianVault = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Path to an Obsidian vault; when set, adds the obsidian MCP server.";
    };
    workConfigDir = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = ".claude-work";
      description = "Folder under the home directory for the work account; when set, adds the `claude-work` command.";
    };
  };

  config = {
    programs.claude-code = {
      enable = true;
      package = inputs.claude-code-nix.packages.${pkgs.stdenv.hostPlatform.system}.default;
      # ~/.claude/CLAUDE.md is a thin importer; content lives in the repo.
      context = "@~/.agents/AGENTS.md\n";
      # Pull programs.mcp.servers in via HM's synthesized `hm` personal
      # plugin (carries an .mcp.json); tools appear as
      # mcp__plugin_hm_<server>__*.
      enableMcpIntegration = true;
    };

    # Declarative MCP servers. Never set `enabled = false` on any of these:
    # a disabled server lands in disabledMcpServerNames, which flips
    # settings.json to a read-only store symlink (see LANDMINE above).
    # The server versions are pinned and bumped by hand.
    programs.mcp = {
      enable = true;
      servers = {
        kagi = {
          command = "op";
          args = [
            "run"
            "--"
            "${pkgs.uv}/bin/uvx"
            "--python"
            "3.13"
            "kagimcp==1.1.0"
          ];
          # op:// reference resolved by `op run` at launch — not a secret.
          env.KAGI_API_KEY = "op://Private/Kagi/api_key";
        };
        fetch = {
          command = "${pkgs.uv}/bin/uvx";
          args = [ "mcp-server-fetch==2026.11.11" ];
        };
      }
      // optionalAttrs (cfg.obsidianVault != null) {
        obsidian = {
          command = "${pkgs.nodejs}/bin/npx";
          args = [
            "-y"
            "@bitbonsai/mcpvault@0.18.4"
            cfg.obsidianVault
          ];
        };
      };
    };

    home.file = mkMerge (
      [
        { ".agents/AGENTS.md".source = mkAgentsLink "AGENTS.md"; }
      ]
      # Skills fan out to both Claude Code and the vendor-neutral ~/.agents dir
      # (read by codex/copilot, wired in later tasks).
      # The links must stay out-of-store: a skill's scripts/setup.sh installs
      # Node packages into its own folder. Run each setup.sh once per machine
      # and again when its package.json changes.
      ++ map (name: {
        ".claude/skills/${name}".source = mkAgentsLink "skills/${name}";
        ".agents/skills/${name}".source = mkAgentsLink "skills/${name}";
      }) skillNames
      ++ map (name: {
        ".claude/commands/${name}".source = mkAgentsLink "commands/${name}";
      }) commandNames
      ++ optionals (cfg.workConfigDir != null) (
        [ { "${cfg.workConfigDir}/CLAUDE.md".text = config.programs.claude-code.context; } ]
        ++ map (name: {
          "${cfg.workConfigDir}/skills/${name}".source = mkAgentsLink "skills/${name}";
        }) workSkillNames
        ++ map (name: {
          "${cfg.workConfigDir}/commands/${name}".source = mkAgentsLink "commands/${name}";
        }) workCommandNames
      )
    );

    home.packages = optional (cfg.workConfigDir != null) claudeWork;

    home.activation.claudeSettingsMerge = hm.dag.entryAfter [ "writeBoundary" ] (
      ''
        run ${settingsMergeScript} \
          ${escapeShellArg "${config.home.homeDirectory}/.claude/settings.json"} \
          ${declaredSettingsFile}
      ''
      + optionalString (cfg.workConfigDir != null) ''
        run ${settingsMergeScript} \
          ${escapeShellArg "${workDirAbs}/settings.json"} \
          ${workDeclaredSettingsFile}
      ''
    );
  };
}
