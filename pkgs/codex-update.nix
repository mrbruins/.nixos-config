{
  coreutils,
  curl,
  gawk,
  gnugrep,
  gnused,
  gnutar,
  gzip,
  jq,
  lib,
  procps,
  stdenv,
  writeShellApplication,
}:

# Installs or updates OpenAI's Codex CLI to its newest release, alphas included,
# with OpenAI's own installer: a static build in ~/.codex/packages/standalone,
# linked from ~/.local/bin. That is the layout `codex update` and T3 Code's
# update button recognise as self-updating. Those two only know the stable
# channel, so this one picks the alpha (docs/adr/0003-seven-day-cooldown.md).
writeShellApplication {
  name = "codex-update";
  runtimeInputs = [
    coreutils
    curl
    gawk
    gnugrep
    gnused
    gnutar
    gzip
    jq
  ]
  # macOS has its own ps, which the installer also knows.
  ++ lib.optional stdenv.hostPlatform.isLinux procps;
  text = ''
    # On PATH, so the installer does not try to edit the shell profile.
    export PATH="$HOME/.local/bin:$PATH"

    # The newest of the two channels: an alpha sorts before its own release.
    tags="$(curl -fsS --retry 3 --max-time 30 https://registry.npmjs.org/-/package/@openai/codex/dist-tags)"
    newest="$(jq -r '.latest, .alpha // empty' <<<"$tags" | sed 's/-/~/' | sort -V | tail -n 1 | sed 's/~/-/')"
    [[ "$newest" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[a-z0-9.]+)?$ ]] || {
      echo "codex-update: unexpected version '$newest'" >&2
      exit 1
    }

    installed="$("$HOME/.local/bin/codex" --version 2>/dev/null | awk '{ print $NF }' || true)"
    if [[ "$installed" == "$newest" ]]; then
      echo "Codex $installed is the newest release."
      exit 0
    fi

    installer="$(curl -fsSL --retry 3 --max-time 60 https://chatgpt.com/codex/install.sh)"
    CODEX_NON_INTERACTIVE=1 /bin/sh -c "$installer" codex-install --release "$newest"
  '';
}
