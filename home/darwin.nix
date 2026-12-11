# home/darwin.nix -- home-manager modules every workstation Mac gets
#
# modules/darwin/workstation.nix imports it. A server Mac does not.

{
  imports = [
    ./apps/firefox.nix
    ./apps/rex.nix
    ./shell/karabiner.nix
  ];
}
