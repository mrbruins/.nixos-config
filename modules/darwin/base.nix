{ pkgs, ... }:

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

  environment.systemPackages = [ pkgs.obscura ];

  # Determinate manages the Nix installation; disable nix-darwin's management.
  nix.enable = false;

  system = {
    checks.verifyNixPath = false;
    primaryUser = user;
    stateVersion = 5;
  };
}
