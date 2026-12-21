# .nixos-config

Nix flake for Michiel's machines: nix-darwin for `MacBook-Pro-Michiel` and `Mac-Studio`, and NixOS for `nas` (deployed) and `agent-host` (a VM). The README covers layout, outputs, bootstrap and day-to-day commands. This file covers what the README does not: how to change the repo safely.

## Ground rules

- **Build, never activate.** Agents evaluate and build. Inspect comin status and timers read-only. Deployment permissions on the NAS do not authorize an agent to accept a generation, submit a switch or reboot. Activation (`rig switch`, `rig update`, `rig rollback`, `darwin-rebuild switch`, `nixos-rebuild switch`, `bootstrap`) is a human action. The MacBook's user may activate any branch, and the Studio's runs `rig update` from `main`; always-on NixOS machines will pull `main`, so for them a reviewed merge is the only path (docs/adr/0001-macbook-does-not-pull.md).
- **Public repository.** Everything committed here is world-readable, including the Nix store paths it produces. Secrets live only in 1Password; nothing here needs one to build or activate. Public keys and hostnames are fine.
- **Branch and PR.** Work on a branch and open a PR against `main`. CI (`.github/workflows/nix-checks.yml`) must pass. Never push to `main` directly.

## Structure conventions

- Hosts in `hosts/<platform>/` are explicit composition roots, and `flake.nix` wires each one up. Imports are always explicit, with one exception: every file in `overlays/` is auto-loaded by `modules/shared/common.nix`.
- What machines share lives in `profiles/`: `cli` (Home Manager, every machine), `workstation` (Home Manager, MacBook) and `server` (NixOS). A tool goes into `cli` only if every machine should have it.
- `modules/darwin/base.nix` holds the settings both Macs share. `hosts/darwin/default.nix` is the MacBook's layer on top of it. `Mac-Studio` imports only `base.nix` and the CLI profile, because it is deliberately minimal.
- Servers use reviewed, supported packages, so NixOS hosts skip `modules/shared`. They track `nixpkgs-stable` and `home-manager-stable`, while the Macs track `nixos-unstable`. `profiles/cli` has to evaluate on both.
- `nas` reuses the TrueNAS pools, host ID, mount prefix and numeric IDs on purpose. Change them only with `docs/nas-cutover.md` in hand, and keep the `nas-storage` test passing. Disks are matched by ID, never by model.
- Never set `allowBroken` or `allowUnsupportedSystem`.
- Files marked as placeholders (the `agent-host` hardware and disk labels) stay placeholders until real inventory replaces them. Write down any assumption you make rather than inventing hardware facts.

## Verifying a change

Run these from the repo root, as fits the change:

1. `nix flake check --all-systems --no-build`: evaluates every host and check.
2. `nix build .#checks.aarch64-darwin.<host>`: builds a Darwin host on a Mac. `x86_64-linux` hosts build only in CI unless a remote builder is configured.
3. `nix fmt -- <changed .nix files>`: formats only what you touched.
4. For a refactor that should not change behaviour, compare `nix eval --raw .#darwinConfigurations.MacBook-Pro-Michiel.config.system.build.toplevel.outPath` before and after. An identical store path proves the change is a no-op for that host. Do the same for every host the refactor touches.

A change is done when the relevant hosts evaluate and build (or CI builds them), formatting is clean, and the README still matches the outputs and layout.

## Updating inputs

A weekly workflow updates branch-tracking inputs that are seven days old, one commit per input. By hand, update one input per change: `nix flake update <input>`, and only to skip the cooldown or for a version-pinned input. `nixpkgs` (unstable, used by the Macs) and `nixpkgs-stable` (used by `agent-host`) are updated and reviewed separately. Homebrew is pinned through the `homebrew-brew` input, and taps are immutable flake inputs, so a new cask tap means a new input.
