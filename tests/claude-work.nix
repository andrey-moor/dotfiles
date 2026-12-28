# Fails when the work Claude account (modules.dev.claude.workConfigDir in
# home/dev/claude.nix) breaks one of its promises. `nix flake check` runs it
# as checks.<system>.claude-work.
#
# For behemoth it fails when:
#   * the work folder is not .claude-work, or the claude-work command is
#     missing from home.packages
#   * CLAUDE_CONFIG_DIR is exported for every shell, which would move bare
#     `claude`, headless jobs and Claude Desktop off ~/.claude
#   * the work folder gets the `hm` plugin (Kagi, Obsidian and fetch MCP
#     servers) or the kb skill or command, which read the personal vault
#   * the work folder lacks CLAUDE.md or one of the shared skills or commands
#   * the claude-work script does not remove an inherited API key, token,
#     base URL or provider switch, or does not set argv[0] to claude-work
# It also fails when the newmac fixture has a work folder or the command.
#
# No check here proves the login is separate. The first run in
# docs/new-mac.md does.
{
  lib,
  self,
  fixtures,
}:
let
  homeOf =
    configuration: configuration.config.home-manager.users.${configuration.config.system.primaryUser};

  packageNames = hm: map (p: p.name or "") hm.home.packages;

  behemoth = homeOf self.darwinConfigurations.behemoth;
  newmac = homeOf fixtures.newmac;

  dir = behemoth.modules.dev.claude.workConfigDir;
  workFiles = lib.filter (path: lib.hasPrefix "${dir}/" path) (lib.attrNames behemoth.home.file);
  personalSkills = map (lib.removePrefix ".claude/") (
    lib.filter (path: lib.hasPrefix ".claude/skills/" path || lib.hasPrefix ".claude/commands/" path) (
      lib.attrNames behemoth.home.file
    )
  );
  forbidden = [
    "skills/claude-code-home-manager"
    "skills/kb"
    "commands/kb"
  ];
  expectedShared = lib.subtractLists forbidden personalSkills;
  workRelative = map (lib.removePrefix "${dir}/") workFiles;

  # The command's script text. It must remove inherited credentials and
  # provider switches, and set argv[0] for session restore.
  wrapper = lib.findFirst (p: (p.name or "") == "claude-work") null behemoth.home.packages;
  wrapperText = if wrapper == null then "" else wrapper.text or "";
  mustStrip = [
    "ANTHROPIC_API_KEY"
    "ANTHROPIC_AUTH_TOKEN"
    "CLAUDE_CODE_OAUTH_TOKEN"
    "ANTHROPIC_BASE_URL"
    "CLAUDE_CODE_USE_BEDROCK"
    "CLAUDE_CODE_USE_VERTEX"
    "ANTHROPIC_PROFILE"
  ];

  failures =
    lib.optional (dir != ".claude-work") "behemoth: workConfigDir is ${toString dir}, not .claude-work"
    ++ lib.optional (
      !(lib.elem "claude-work" (packageNames behemoth))
    ) "behemoth: home.packages lacks claude-work"
    ++ lib.optional (
      behemoth.home.sessionVariables ? CLAUDE_CONFIG_DIR
    ) "behemoth: CLAUDE_CONFIG_DIR is exported for every shell"
    ++ map (path: "behemoth: the work folder gets ${path}") (lib.intersectLists forbidden workRelative)
    ++ lib.optional (!(lib.elem "CLAUDE.md" workRelative)) "behemoth: the work folder lacks CLAUDE.md"
    ++ map (path: "behemoth: the work folder lacks ${path}") (
      lib.subtractLists workRelative expectedShared
    )
    ++ map (name: "behemoth: claude-work keeps an inherited ${name}") (
      lib.filter (name: !(lib.hasInfix name wrapperText)) mustStrip
    )
    ++ lib.optional (
      !(lib.hasInfix "unset \"$name\"" wrapperText)
    ) "behemoth: claude-work unsets nothing"
    ++ lib.optional (
      !(lib.hasInfix "export ANTHROPIC_CONFIG_DIR=\"$CLAUDE_CONFIG_DIR/anthropic\"" wrapperText)
    ) "behemoth: claude-work does not move ANTHROPIC_CONFIG_DIR into the work folder"
    ++ lib.optional (
      !(lib.hasInfix "exec -a claude-work" wrapperText)
    ) "behemoth: claude-work does not set argv[0] for session restore"
    ++ lib.optional (newmac.modules.dev.claude.workConfigDir != null) "newmac: has a work folder"
    ++ lib.optional (lib.elem "claude-work" (packageNames newmac)) "newmac: has claude-work";
in
if failures != [ ] then
  throw "FAIL ${lib.concatStringsSep "; " failures}"
else
  "ok behemoth's claude-work folder has ${toString (lib.length workFiles)} managed files and no personal ones, newmac has none"
