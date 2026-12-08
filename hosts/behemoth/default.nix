# Behemoth -- the main workstation Mac (nix-darwin + home-manager)
#
# Everything a workstation Mac shares comes from modules/darwin/workstation.nix.
# This file adds what belongs to this machine: its names, the Linux builder's
# size and two host roles, the containers with the LLM gateway and the
# YubiKey lent to rocinante.
#
# docs/new-mac.md is the runbook. README.md in this directory lists what
# differs on this machine.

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

  networking.hostName = "behemoth";
  networking.computerName = "Behemoth";
}
