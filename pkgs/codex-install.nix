{
  coreutils,
  curl,
  gawk,
  gnugrep,
  gnused,
  gnutar,
  gzip,
  lib,
  procps,
  stdenv,
  writeShellApplication,
}:

# Installs OpenAI's Codex CLI when it is missing, at the latest stable release,
# with OpenAI's own installer: a static build in ~/.codex/packages/standalone,
# linked from ~/.local/bin. In that layout Codex updates itself, through
# `codex update` or T3 Code's update button, so nothing here updates it.
writeShellApplication {
  name = "codex-install";
  runtimeInputs = [
    coreutils
    curl
    gawk
    gnugrep
    gnused
    gnutar
    gzip
  ]
  # macOS has its own ps, which the installer also knows.
  ++ lib.optional stdenv.hostPlatform.isLinux procps;
  text = ''
    [[ ! -x "$HOME/.local/bin/codex" ]] || exit 0

    # ~/.local/bin on PATH, so the installer does not try to edit the shell
    # profile; the system's own directories, because activation has neither.
    export PATH="$HOME/.local/bin:$PATH:/usr/bin:/bin"
    installer="$(curl -fsSL --retry 3 --max-time 60 https://chatgpt.com/codex/install.sh)"
    CODEX_NON_INTERACTIVE=1 timeout 240 /bin/sh -c "$installer"
  '';
}
