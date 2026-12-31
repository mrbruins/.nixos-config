{ lib, pkgs, ... }:

let
  user = "michielbruins";
in

# The NAS: storage, SMB shares, Docker stacks and the Home Assistant VM.
# Install and cutover steps are in docs/nas-cutover.md.
{
  imports = [
    ../../profiles/server
    ../../profiles/remote-agent.nix
    ./nas/alerts.nix
    ./nas/ardia.nix
    ./nas/disko.nix
    ./nas/docker.nix
    ./nas/hardware.nix
    ./nas/home-assistant.nix
    ./nas/networking.nix
    ./nas/rex.nix
    ./nas/samba.nix
    ./nas/snapshots.nix
    ./nas/storage.nix
    ./nas/triage-agent.nix
    ./nas/updates.nix
  ];

  nixpkgs.overlays = [ (import ../../overlays/obscura.nix) ];
  environment.systemPackages = [ pkgs.obscura ];

  # As on TrueNAS and in the stacks. Without it /etc/localtime is missing, and
  # Docker creates it as a directory for containers that bind-mount it.
  time.timeZone = "Europe/Amsterdam";

  boot.loader = {
    systemd-boot = {
      enable = true;
      configurationLimit = 20;
    };
    efi.canTouchEfiVariables = true;
  };

  # Same numeric owner as on TrueNAS: the pools and the containers use it.
  users = {
    groups.${user}.gid = 3000;
    users.${user} = {
      uid = 3000;
      group = lib.mkForce user;
    };
  };

  # Set once at first install; do not change afterwards.
  system.stateVersion = "26.05";
}
