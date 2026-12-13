{ config, lib, ... }:

let
  user = "michielbruins";
  rex = config.home-manager.users.${user}.programs.rex.package;
in

# Rex, Superlogical's terminal multiplexer: a personal server for the human
# account, from Superlogical's flake (the `rex` input). Clients reach it over
# SSH (ssh://michielbruins@nas), so it opens no port and needs no new
# credentials. Its sessions run as that account and survive disconnects.
{
  home-manager.users.${user} = {
    # A systemd user service, so the server and its sessions outlive any one
    # client. Updates don't restart it; `systemctl --user restart rex` does.
    services.rex.enable = true;
    # home-manager writes no ~/.ssh/config here; the guard is system-wide below.
    programs.rex.sshGuard = false;
  };

  # The Rex iOS app's SSH speaks only hmac-sha2-256, not the -etm MACs that are
  # NixOS's default. mkOptionDefault adds it to that default list, so sshd keeps
  # offering (and preferring) the stronger ones.
  services.openssh.settings.Macs = lib.mkOptionDefault [ "hmac-sha2-256" ];

  # The user service starts at boot, without a login (also set by remote-agent).
  users.users.${user}.linger = true;

  # Rex's ssh guard: ssh from a Rex terminal sends xterm-256color to hosts that
  # lack Rex's terminfo entry.
  programs.ssh.extraConfig = ''
    Include ${rex}/share/rex/ssh_config.d/50-rex.conf
  '';
}
