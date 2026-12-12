{ pkgs, ... }:

# Language servers that Claude Code's official LSP plugins start from PATH
# (typescript-lsp, pyright-lsp, csharp-lsp), for the Macs that run agents.
# A nix-darwin or NixOS module. The NAS leaves it out: its agents look after the
# NAS itself, and csharp-ls brings a whole .NET SDK.
#
# No global `typescript`: the plugin's README asks for one only as a fallback
# tsserver. Nixpkgs patches typescript-language-server to fall back to its own
# TypeScript 5, and a project's node_modules comes first anyway.
{
  environment.systemPackages = with pkgs; [
    csharp-ls # brings its own .NET SDK
    pyright # pyright-langserver
    typescript-language-server
  ];
}
