# home/apps/rex.nix -- Rex (terminal multiplexer) config
#
# Config only: the app is the Homebrew cask rex-app. Out-of-store symlink, so
# an edit in the repo needs no switch. Reload Rex with ctrl+space, then q.
# Only init.lua is linked: ~/.config/rex belongs to the app.
#
# The server also serves over its own Tailscale node, so Rex on the iPad
# reaches it (Settings, Server, Tailscale). The sign-in to Tailscale and
# "Limit access to your Tailscale account" stay in the app.

{
  dotfilesDir,
  config,
  ...
}:

{
  config = {
    xdg.configFile."rex/init.lua".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfilesDir}/config/rex/init.lua";

    # Read back from the app with `defaults read com.superlogical.rex` on
    # behemoth, 2026-12-13.
    targets.darwin.defaults."com.superlogical.rex"."rex.server.tailnet-enabled" = true;
  };
}
