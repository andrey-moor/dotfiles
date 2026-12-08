# home/linux/theme.nix -- home-manager side of the theme
#
# Role modules read modules.desktop.theme.data. catppuccin/nix is not
# enabled: its ports read their palette through import-from-derivation,
# which needs a Linux build during evaluation and so breaks evaluation on
# behemoth and in `nix flake check --all-systems`. The palette here is the
# single source.
{
  lib,
  config,
  pkgs,
  ...
}:

with lib;
let
  cfg = config.modules.desktop.theme;
  theme = import ../../lib/theme.nix { inherit pkgs; };
in
{
  options.modules.desktop.theme = {
    name = mkOption {
      type = types.str;
      default = "catppuccin";
      description = "Theme directory under themes/.";
    };

    cursorSize = mkOption {
      type = types.int;
      default = 24;
      description = "Cursor size in pixels.";
    };

    data = mkOption {
      type = types.attrs;
      readOnly = true;
      default = theme cfg.name;
      description = "The lib/theme.nix result for the chosen name.";
    };
  };

  options.modules.desktop.terminalDesktopEntry = mkOption {
    type = types.str;
    default = "Alacritty.desktop";
    description = "Desktop file id of the terminal xdg-terminal-exec launches.";
  };

  config = {
    # Themes carry no cursor set, so the cursor stays catppuccin for every
    # palette. The mode picks the variant, so a light theme gets a light cursor.
    home.pointerCursor = {
      enable = true;
      gtk.enable = true;
      size = cfg.cursorSize;
      package =
        if cfg.data.mode == "light" then
          pkgs.catppuccin-cursors.latteLight
        else
          pkgs.catppuccin-cursors.mochaDark;
      name =
        if cfg.data.mode == "light" then
          "catppuccin-latte-light-cursors"
        else
          "catppuccin-mocha-dark-cursors";
    };
  };
}
