# home/dev.nix -- dev tooling every workstation gets
#
# Host-specific dev tools are imported by the host or its role instead:
#   codex-gateway  the containers role (modules/darwin/containers.nix)
#   copilot        workstation Macs, rocinante
#   herdr          workstation Macs
#   hunk           workstation Macs, rocinante
#   lmstudio       rocinante
#   python         rocinante

{
  imports = [
    ./dev/bazel.nix
    ./dev/claude.nix
    ./dev/codex.nix
    ./dev/go.nix
    ./dev/jj.nix
    ./dev/kubernetes.nix
    ./dev/neovim.nix
    ./dev/nix.nix
    ./dev/opencode.nix
    ./dev/poppler.nix
    ./dev/runtimes.nix
    ./dev/rust.nix
    ./dev/terraform.nix
    ./dev/vscode.nix
  ];
}
