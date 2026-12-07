# home/linux/desktop/clipboard.nix -- clipboard history
#
# vicinae keeps the history (spec section 2). cliphist is not installed unless
# that proves insufficient. This module exists so the role has a home. Any
# history tool here must skip CLIPBOARD_STATE=sensitive. vicinae stores its history in plaintext under the user's state dir, and
# it drops any selection a client marks sensitive, such as a password manager
# copy.
{ pkgs, ... }:
{
  home.packages = [ pkgs.wl-clipboard ];
}
