{
  pkgs,
  op ? "op",
}:

# Interim (homelab-agent-platform, docs/runbooks/interim-agent-access.md, A2/A3):
# prints a one-hour installation token of the GitHub App `mrbruins-agent`. The
# App's ID and private key are read with the 1Password service account
# `agent-interim`, whose token the human put in ~/.config/op/service-account-token.
# Git uses it as a credential helper; for gh: GH_TOKEN=$(agent-github-token) gh ...
pkgs.writeShellApplication {
  name = "agent-github-token";
  runtimeInputs = [
    pkgs.curl
    pkgs.jq
    pkgs.openssl
  ];
  text = ''
    token_file="$HOME/.config/op/service-account-token"
    if [ ! -r "$token_file" ]; then
      echo "agent-github-token: $token_file missing" >&2
      exit 1
    fi
    OP_SERVICE_ACCOUNT_TOKEN=$(cat "$token_file")
    export OP_SERVICE_ACCOUNT_TOKEN
    # Another account can hold the App's key in a vault of its own.
    item="''${AGENT_GITHUB_APP_ITEM:-op://Agent - interim/GitHub App - agent-interim}"
    app_id=$(${op} read "$item/username")
    key=$(${op} read "$item/credential")

    b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
    now=$(date +%s)
    header=$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)
    payload=$(printf '{"iat":%d,"exp":%d,"iss":"%s"}' $((now - 60)) $((now + 540)) "$app_id" | b64url)
    signature=$(printf '%s.%s' "$header" "$payload" |
      openssl dgst -sha256 -sign <(printf '%s\n' "$key") | b64url)
    jwt="$header.$payload.$signature"

    api() { curl -fsS -H "Authorization: Bearer $jwt" -H "Accept: application/vnd.github+json" "$@"; }
    # The App is installed once, on the human's account, for the chosen repositories.
    installation=$(api https://api.github.com/app/installations | jq -r '.[0].id')
    api -X POST "https://api.github.com/app/installations/$installation/access_tokens" | jq -r .token
  '';
}
