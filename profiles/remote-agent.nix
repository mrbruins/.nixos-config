{ pkgs, pkgs-unstable, ... }:

let
  user = "michielbruins";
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
    pkgs.nodejs_24
    pkgs.git
    # Unstable: Claude Code changes weekly, and the stable channel lags months.
    pkgs-unstable.claude-code
  ];

  # T3's Linux release is a generic dynamically linked binary.
  programs.nix-ld.enable = true;

  # The T3 service is a systemd user unit; lingering starts it at boot.
  users.users.${user}.linger = true;

  # `t3 pair --tailscale` publishes T3 on the tailnet with Tailscale Serve
  # (https://<host>.<tailnet>.ts.net, tailnet only), which tailscaled allows
  # only for root or its operator. The account is already effectively root
  # (docker), so this adds no real privilege.
  services.tailscale.extraSetFlags = [ "--operator=${user}" ];
}
