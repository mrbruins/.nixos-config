{ lib, pkgs, ... }:

let
  user = "michielbruins";
in

# Portable nix-darwin baseline shared by every Mac host (MacBook, Mac Studio).
# Keep laptop- and GUI-specific settings in the host profiles.
{
  imports = [
    ../shared
    ./rig.nix
  ];

  # Determinate manages the Nix installation; disable nix-darwin's management.
  nix.enable = false;

  system = {
    checks.verifyNixPath = false;
    primaryUser = user;
    stateVersion = 5;
  };

  # Keeps the Codex CLI at its newest release (pkgs/codex-update.nix). A daemon
  # running as the user, not an agent: the Studio has no desktop login.
  launchd.daemons.codex-update = {
    command = lib.getExe (pkgs.callPackage ../../pkgs/codex-update.nix { });
    serviceConfig = {
      UserName = user;
      GroupName = "staff";
      RunAtLoad = true;
      StartInterval = 3600;
      ProcessType = "Background";
      EnvironmentVariables = {
        HOME = "/Users/${user}";
        USER = user;
        PATH = "/usr/bin:/bin:/usr/sbin:/sbin";
      };
      StandardOutPath = "/Users/${user}/Library/Logs/codex-update.log";
      StandardErrorPath = "/Users/${user}/Library/Logs/codex-update.log";
    };
  };
}
