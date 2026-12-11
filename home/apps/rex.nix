# home/apps/rex.nix -- Rex (terminal multiplexer) config
#
# Config only: the app is the Homebrew cask rex-app. Out-of-store symlink, so
# an edit in the repo needs no switch. Reload Rex with ctrl+space, then q.
# Only init.lua is linked: ~/.config/rex belongs to the app.

{
  dotfilesDir,
  config,
  ...
}:

{
  config = {
    xdg.configFile."rex/init.lua".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/config/rex/init.lua";
  };
}
