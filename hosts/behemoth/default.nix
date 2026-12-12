# Behemoth -- the main workstation Mac (nix-darwin + home-manager)
#
# Everything a workstation Mac shares comes from modules/darwin/workstation.nix.
# This file adds what belongs to this machine: its names, the Linux builder's
# size and two host roles, the containers with the LLM gateway and the
# YubiKey lent to rocinante.
#
# docs/new-mac.md is the runbook. README.md in this directory lists what
# differs on this machine.

{ user, ... }:

{
  imports = [
    ../../modules/darwin/default.nix
    ../../modules/darwin/containers.nix
    ../../modules/darwin/workstation.nix
    ../../modules/darwin/yubikey-share.nix
  ];

  # Determinate's native Linux builder (Virtualization framework). It builds
  # aarch64-linux and x86_64-linux derivations on this Mac. Access is per
  # FlakeHub account and was granted on 2026-10-07. Keep cpuCount at 1, the
  # vendor measured more CPUs as slower. The nixpkgs VM builder is not used:
  # the module allows only one of the two.
  #
  # Memory is also the builder's disk. Its build directory is a tmpfs sized
  # at half of this value, and there is no separate disk setting. At 16 GB,
  # builds had 7.8 GB of scratch space and terraform's test link failed with
  # "no space left on device" (2026-11-16). 48 GB gives 24 GB.
  determinateNix.determinateNixd.builder = {
    state = "enabled";
    memoryBytes = 48 * 1024 * 1024 * 1024;
  };

  # Remote Login, keys only. PasswordAuthentication off alone leaves
  # keyboard-interactive on, which hands the login to PAM and its password
  # prompt, so both are off. The key is the personal 1Password key, the same
  # public half as in home/shell/onepassword.nix and modules/nixos/base.nix.
  # nix-darwin writes it to /etc/ssh/nix_authorized_keys.d, which sshd reads
  # next to ~/.ssh/authorized_keys.
  services.openssh = {
    enable = true;
    extraConfig = ''
      PasswordAuthentication no
      KbdInteractiveAuthentication no
    '';
  };
  users.users.${user}.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICdtwwW6A7j8vesJzYxp06VugC0Go+q1rBCbTXbCzSfs"
  ];

  # Time Machine leaves these out, on top of modules/darwin/time-machine.nix.
  # They are scratch and build output of the bytecode work, which can be made
  # again. Its sources, rg-judge, rg-toolchains, the repo's .git, ghidra, bin,
  # data, src and harness stay in the backup.
  modules.darwin.timeMachine = {
    excludePaths = [
      "rg-w12"
      "rg-mf"
      "rg-lib-scratch"
      "rg-byteid"
      "Documents/Personal/bytecode/.claude/worktrees"
      "Documents/Personal/bytecode/build"
      "Documents/Personal/bytecode/Testing"
      "Documents/Personal/bytecode/.pytest_cache"
      "Documents/Personal/bytecode/.direnv"
      "Documents/Personal/bytecode/tmp"
    ];
    # Everything in k37-scratch except console, which stays backed up. An
    # entry made there after a switch is backed up until the next switch.
    excludeContentsExcept."k37-scratch" = [ "console" ];
  };

  networking.hostName = "behemoth";
  networking.computerName = "Behemoth";
}
