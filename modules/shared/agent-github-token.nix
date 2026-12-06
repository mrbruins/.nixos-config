{
  pkgs,
  op ? "op",
}:

# Interim (homelab-agent-platform, docs/runbooks/interim-agent-access.md, A2/A3):
# prints the agent's GitHub token, read with the 1Password service account
# `agent-interim`, whose token the human put in ~/.config/op/service-account-token.
# Git uses it as a credential helper; for gh: GH_TOKEN=$(agent-github-token) gh ...
pkgs.writeShellApplication {
  name = "agent-github-token";
  text = ''
    token_file="$HOME/.config/op/service-account-token"
    if [ ! -r "$token_file" ]; then
      echo "agent-github-token: $token_file missing" >&2
      exit 1
    fi
    OP_SERVICE_ACCOUNT_TOKEN=$(cat "$token_file")
    export OP_SERVICE_ACCOUNT_TOKEN
    exec ${op} read "op://Agent - interim/GitHub - agent-interim/credential"
  '';
}
