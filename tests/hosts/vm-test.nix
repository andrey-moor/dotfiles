# The workstation Mac that scripts/vm-test bootstraps in a clean macOS VM.
# CI evaluates it like the other fixtures. flake.nix builds it for the image's
# account, admin, and offers it as a host only inside the VM.
#
# It is a workstation Mac minus what a VM cannot do. Most of that is left out
# by role, because this file imports neither role nor sets the host option:
#   * the Linux builder (determinateNix.determinateNixd.builder, set by
#     behemoth). A macOS guest has no nested virtualization.
#   * containers.nix (OrbStack and the gateway agent), for the same reason.
#   * yubikey-share.nix. A VM has no YubiKey.
# Kept on purpose, and why:
#   * Touch ID for sudo. nix-darwin writes `auth sufficient pam_tid.so`, and
#     sufficient falls through to the next method when there is no sensor.
#     The image's sudo needs no password at all.
#   * 1Password and the files that point at it. They are static files, and no
#     activation step calls op. Its sign-in stays a doctor todo.
#   * Casks whose extension waits for approval: little-snitch,
#     karabiner-elements, tailscale-app, obs, imaging-edge. They install, and
#     doctor reports each extension as a todo. betterdisplay is a plain app.
# Mac App Store apps need nothing here: workstation.nix does not set masApps,
# and doctor reports the App Store table of docs/new-mac.md as todos.
{ lib, ... }:
let
  # The workstation's cask list, read from the module itself, so this file
  # never holds a copy of it. Only the literal list is read, so the empty
  # arguments are never used.
  workstationCasks =
    (import ../../modules/darwin/workstation.nix {
      config = { };
      pkgs = { };
    }).homebrew.casks;

  # Casks a VM cannot take, from their definitions in the pinned homebrew-cask:
  #   parallels    its postflight runs `inittool init` as root, which sets up
  #                a hypervisor. A macOS guest cannot run one, and a failed
  #                postflight would stop brew bundle and every later step.
  #   mullvad-vpn  its pkg starts a root daemon, net.mullvad.daemon. On
  #                behemoth that daemon holds UDP port 53 and breaks DNS for a
  #                VM (hosts/behemoth/README.md). Inside the guest it would sit
  #                on the network the whole test downloads through.
  excluded = [
    "parallels"
    "mullvad-vpn"
  ];
in
{
  imports = [
    ../../modules/darwin/default.nix
    ../../modules/darwin/workstation.nix
  ];

  networking.hostName = "vm-test";

  homebrew.casks = lib.mkForce (lib.subtractLists excluded workstationCasks);

  # A name that is no longer in the workstation's list would be dropped
  # silently. This makes it an evaluation error instead.
  assertions = map (name: {
    assertion = lib.elem name workstationCasks;
    message = "tests/hosts/vm-test.nix excludes cask `${name}`, which workstation.nix no longer declares.";
  }) excluded;
}
