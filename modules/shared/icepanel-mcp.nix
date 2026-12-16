{
  pkgs,
  op ? "op",
}:

# Interim (homelab-agent-platform, docs/runbooks/interim-agent-access.md, A8):
# the IcePanel MCP server, through the LiteLLM gateway, as a stdio MCP server.
# T3 Code starts it for the IcePanel project only, for every harness there.
#
# The LiteLLM key is read with the 1Password service account `agent-icepanel`
# (read-only on the vault "Agent - icepanel"), whose token the human put in
# ~/.config/op/icepanel-service-account-token. mcp-proxy sends the key as
# `Authorization: Bearer` from API_ACCESS_TOKEN, so it never appears in argv.
pkgs.writeShellApplication {
  name = "icepanel-mcp";
  runtimeInputs = [ pkgs.mcp-proxy ];
  text = ''
    token_file="$HOME/.config/op/icepanel-service-account-token"
    if [ ! -r "$token_file" ]; then
      echo "icepanel-mcp: $token_file missing" >&2
      exit 1
    fi
    API_ACCESS_TOKEN=$(OP_SERVICE_ACCOUNT_TOKEN=$(cat "$token_file") \
      ${op} read "op://Agent - icepanel/LiteLLM - icepanel/credential")
    export API_ACCESS_TOKEN
    exec mcp-proxy --transport streamablehttp https://litellm.m11s.nl/mcp/icepanel
  '';
}
