# home/dev/runtimes.nix -- Python and Node.js package runners (uvx, npx)

{
  pkgs,
  ...
}:

{
  home.packages = with pkgs; [
    uv # Python package runner (uvx)
    nodejs # Node.js runtime (npx)
  ];
}
