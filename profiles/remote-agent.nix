{
  lib,
  pkgs,
  pkgs-unstable,
  ...
}:

let
  user = "michielbruins";
  op = "${pkgs-unstable._1password-cli}/bin/op";
  agentGithubToken = import ../modules/shared/agent-github-token.nix { inherit pkgs op; };
in

# Interim: T3 Code and Claude Code on a NixOS host, so agent sessions keep
# running when the MacBook's connection drops. They run as the human account,
# without a sandbox, until the agent-host VM and devvm cells exist
# (homelab-agent-platform, docs/decisions.md, D-interim-remote-agents).
#
# T3 itself is not declared: `npx t3@latest up` installs it as a systemd user
# service and updates itself, like the desktop app. This module provides what
# it needs: Node, Claude Code, Git and a user manager that runs without a login.
{
  environment.systemPackages = [
    (pkgs.callPackage ../pkgs/nodejs.nix { })
    pkgs.git
    # Unstable: Claude Code changes weekly, and the stable channel lags months.
    pkgs-unstable.claude-code
    pkgs-unstable._1password-cli
    agentGithubToken
  ];

  # Git pushes to GitHub with the agent's own token (A2), not the human's.
  programs.git = {
    enable = true;
    config.credential."https://github.com".helper =
      "!f() { test \"$1\" = get && echo username=x-access-token && echo password=$(${agentGithubToken}/bin/agent-github-token); }; f";
  };

  # Narrow sudo for the agent (A1): deploy merged changes and test alerts without
  # the human's password. Arguments are exact, so nothing else is allowed.
  security.sudo.extraRules = [
    {
      users = [ user ];
      commands =
        map
          (command: {
            inherit command;
            options = [ "NOPASSWD" ];
          })
          [
            "/run/current-system/sw/bin/comin confirmation accept"
            "/run/current-system/sw/bin/comin suspend"
            "/run/current-system/sw/bin/comin resume"
            "/run/current-system/sw/bin/comin fetch"
            "/run/current-system/sw/bin/systemctl start nas-alert-monthly.service"
          ];
    }
  ];

  # T3's Linux release is a generic dynamically linked binary, and so is the
  # Chrome it downloads for its browser tabs (~/.t3/tools/chrome-headless-shell),
  # which needs these libraries on top of nix-ld's defaults.
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      alsa-lib
      at-spi2-core # also libatk and libatk-bridge
      dbus
      expat
      glib
      libgbm
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxrandr
      nspr
      nss
    ];
  };

  # The T3 service is a systemd user unit; lingering starts it at boot.
  users.users.${user}.linger = true;

  # T3 writes its own unit, without ~/.local/bin on PATH, where Codex installs
  # and updates itself. This drop-in adds it, from the unit's next start.
  systemd.user.services.t3code = {
    overrideStrategy = "asDropin";
    environment.PATH = lib.mkForce (
      lib.concatStringsSep ":" [
        "%h/.local/bin"
        "/run/wrappers/bin"
        "%h/.nix-profile/bin"
        "/nix/profile/bin"
        "%h/.local/state/nix/profile/bin"
        "/etc/profiles/per-user/${user}/bin"
        "/nix/var/nix/profiles/default/bin"
        "/run/current-system/sw/bin"
      ]
    );
  };

  # `t3 pair --tailscale` publishes T3 on the tailnet with Tailscale Serve
  # (https://<host>.<tailnet>.ts.net, tailnet only), which tailscaled allows
  # only for root or its operator. The account is already effectively root
  # (docker), so this adds no real privilege.
  services.tailscale.extraSetFlags = [ "--operator=${user}" ];
}
