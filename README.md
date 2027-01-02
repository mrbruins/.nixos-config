# nixos-config

A Nix flake managing **macOS** (nix-darwin) and **NixOS** system configuration for `michielbruins`. The Macs track `nixos-unstable`; the NixOS agent host tracks the stable `nixos-26.05` channel (see [Nixpkgs channels](#nixpkgs-channels)). The NAS runs NixOS since 26 November 2026.

| Host | Output | Platform | Status |
|---|---|---|---|
| MacBook Pro (M3 Max) | `darwinConfigurations.MacBook-Pro-Michiel` | aarch64-darwin | In use |
| Mac Studio (M1 Max, future inference) | `darwinConfigurations.Mac-Studio` | aarch64-darwin | In use; interim remote agents |
| NAS | `nixosConfigurations.nas` | x86_64-linux | In use since 26 November 2026 ([cutover](docs/nas-cutover.md)); interim remote agents |
| Agent host (VM) | `nixosConfigurations.agent-host` | x86_64-linux | Not yet deployed; hardware and disk layout are placeholders |

## Features

- One command-line profile on every machine, on macOS and Linux
- [Home Manager](https://github.com/nix-community/home-manager) for user-level dotfiles (zsh, git, tmux, vim, etc.)
- [nix-darwin](https://github.com/LnL7/nix-darwin) for macOS system management
- [nix-homebrew](https://github.com/zhaofengli-wip/nix-homebrew) for declarative Homebrew cask management
- [nix-plist-manager](https://github.com/sushydev/nix-plist-manager) to capture and re-apply macOS settings on demand, outside `rig switch` (see [macOS settings](#macos-settings))

## Repository Structure

```
├── flake.nix               # Entry point; inputs and system outputs
├── assets/icon.svg         # Project icon (the NixOS snowflake), not used by Nix
├── .github/
│   ├── scripts/            # CI helpers: which hosts changed, flake input updates
│   └── workflows/          # CI: flake evaluation and builds of changed hosts
├── hosts/
│   ├── darwin/
│   │   ├── MacBook-Pro-Michiel.nix  # MacBook entry point
│   │   ├── default.nix              # MacBook profile (GUI, dock, casks)
│   │   └── Mac-Studio.nix           # Mac Studio entry point
│   └── nixos/
│       ├── nas.nix                  # NAS entry point; its parts are in nas/
│       ├── agent-host.nix           # NixOS agent-host VM entry point
│       └── agent-host/hardware.nix  # Placeholder VM hardware and disks
├── devshells/              # language tools for projects without their own devshell
├── profiles/               # cli, workstation and server: what machines share
├── modules/
│   ├── shared/             # Cross-platform system features
│   └── darwin/             # macOS-only config (base, casks, dock)
├── pkgs/                   # Packages nixpkgs lacks: Node with the latest npm major, Ardia
├── overlays/               # Custom nixpkgs overlays (auto-loaded when present)
├── settings/               # Captured macOS settings, applied only by apply-settings
│   ├── <host>/system.nix   # System Settings per Mac, written by capture-settings
│   ├── shared.nix          # Optional, hand-written: settings both Macs share
│   ├── ignore.txt          # Option paths capture-settings leaves out
│   └── apps/               # manifest (domains and keys) and captured <domain>.plist
├── lib/                    # Helpers for the settings apps
└── apps/                   # Build/deploy shell scripts per architecture
    └── aarch64-darwin/
```

## Configuration Architecture

Hosts are explicit composition roots. What machines share lives in these profiles:

| Profile | Kind | Contents |
|---|---|---|
| `profiles/cli` | Home Manager | Shell, editor, command-line tools, direnv, and the seven-day cooldown for npm, Bun and uv. Every machine has it. |
| `profiles/workstation` | Home Manager | Adds runtimes, fonts, and SSH and Git configuration. MacBook only. |
| `profiles/server` | NixOS | Key-only SSH, Tailscale, one human account, pulling `main`, and the CLI profile. |
| `profiles/language-servers.nix` | nix-darwin or NixOS | Language servers for Claude Code's LSP plugins (TypeScript, Pyright, C#). Both Macs. |

Imports are explicit; there is no module registry or automatic import tree.

```mermaid
flowchart TD
  Flake[flake.nix] --> Mac[MacBook-Pro-Michiel]
  Flake --> Studio[Mac-Studio]
  Flake --> Agent[agent-host]
  Flake --> Linux[any Linux machine]
  Mac --> Base[modules/darwin/base.nix]
  Studio --> Base
  Base --> Shared[modules/shared]
  Mac --> Workstation[profiles/workstation]
  Agent --> Server[profiles/server]
  Workstation --> CLI[profiles/cli]
  Studio --> CLI
  Server --> CLI
  Linux --> CLI
```

`modules/darwin/base.nix` holds the settings every Mac shares (Determinate-managed Nix, primary user, state
version, shared modules). Laptop and GUI settings stay in the MacBook profile. The Mac Studio leaves
out casks, Mac App Store apps, dock and input settings, and has Homebrew only for oMLX and Ardia. It adds key-only Remote
Login, Tailscale, 1Password and oMLX for LiteLLM on the NAS, never sleeps, and restarts after a power failure. It does not touch SIP,
Gatekeeper, FileVault or Screen Sharing. NixOS hosts do not import `modules/shared`.

### Flake outputs

| Output | Contents |
|---|---|
| `darwinConfigurations.MacBook-Pro-Michiel` | MacBook system (also exposed as the legacy alias `darwinConfigurations.aarch64-darwin`) |
| `darwinConfigurations.Mac-Studio` | Mac Studio system |
| `nixosConfigurations.{nas,agent-host}` | NAS and agent-host VM systems |
| `checks.aarch64-darwin.{MacBook-Pro-Michiel,Mac-Studio}` | Darwin system closures |
| `checks.x86_64-linux.{nas,agent-host,linux-cli}` | NixOS system closures and the CLI profile on Linux |
| `checks.x86_64-linux.nas-alerts` | VM test: an alert becomes a mail |
| `checks.x86_64-linux.nas-storage` | VM test: TrueNAS-style pools, Docker and Samba after a boot |
| `checks.x86_64-linux.triage-agent` | VM test: the alert triage account can only restart listed containers |
| `homeConfigurations."michielbruins@{x86_64,aarch64}-linux"` | The CLI profile on a Linux machine this repository does not manage |
| `apps`, `devShells`, `formatter` | Imperative scripts (including the [settings apps](#macos-settings)), dev shell, `nixfmt` |

### Any other Linux machine

```bash
nix run github:nix-community/home-manager/release-26.05 -- switch --flake github:mrbruins/.nixos-config#michielbruins@x86_64-linux
```

### Nixpkgs channels

The Macs follow `nixpkgs` (`nixos-unstable`), as before, because nix-darwin `master` and Home Manager
track unstable. The agent host follows a separate `nixpkgs-stable` input (`nixos-26.05`). It is a
headless server that hosts other workloads, so it should get security backports without the churn of
unstable, and its updates can be reviewed apart from the Macs. Moving it to the next stable release
(`nixos-26.11`) is a deliberate input change; `system.stateVersion` stays `26.05`.

### Agent host placeholders

`hosts/nixos/agent-host/hardware.nix` assumes a UEFI (OVMF) VM with virtio devices, a root ext4 file system
labelled `nixos` and an EFI system partition labelled `boot`. Replace it with real values from
`nixos-generate-config` after the TrueNAS VM exists. Nested KVM needs the VM's CPU mode set to host
passthrough in TrueNAS. The user `michielbruins` logs in with SSH keys only and has no password, so set
one on the console before using `sudo`. Join the tailnet with `sudo tailscale up --qr`.

## Bootstrap — fresh Mac

Nothing here needs a secret, an SSH key or a checkout.

**Before wiping.** Finish and verify the backups, then unplug every external drive.

**Wipe and first login (by hand).**

1. System Settings → General → Transfer or Reset → Erase All Content and Settings.
2. In Setup Assistant, create the account `michielbruins` and turn on FileVault. Store the recovery key
   somewhere that works without this Mac.
3. In Terminal:

   ```bash
   curl -fsSLo /tmp/bootstrap https://raw.githubusercontent.com/mrbruins/.nixos-config/main/apps/aarch64-darwin/bootstrap
   bash /tmp/bootstrap Mac-Studio   # or MacBook-Pro-Michiel
   ```

   It installs the Command Line Tools and a pinned Determinate Nix, builds the host from GitHub, and asks
   before it activates anything.

**After the bootstrap (by hand).**

1. Open 1Password, choose the QR code sign-in, and scan the code with 1Password on your iPhone. If the app
   does not offer it, use the Secret Key or the setup code from 1Password.com.
2. In 1Password → Settings → Developer, turn on the SSH agent and the CLI integration.
3. Clone this repository to `~/.nixos-config`, for `rig`. On the Studio, use `https://github.com/mrbruins/.nixos-config.git`,
   which needs no key. On the MacBook, clone over SSH, then run `rig link` for the private dotfiles.
4. Join the tailnet. On the MacBook, sign in to the Tailscale app. On the Studio, run `sudo tailscale up --qr`
   and scan the code; the new node is called `mac-studio`, so remove the old one in the admin console.
5. Restore the captured macOS settings with `nix run github:mrbruins/.nixos-config#apply-settings`, if this
   host has any, and work through the [manual checklist](#what-apply-settings-cannot-restore).
6. Studio only: from another Mac, check that `ssh michielbruins@<LAN address>` works with your key and that
   `ssh -o PubkeyAuthentication=no` is refused.
7. Studio only: restart without logging in, then run `ssh michielbruins@<LAN address>` from the LAN. macOS asks for the
   account password once, unlocks FileVault and disconnects; the next connection uses your key. Do this while
   you can still reach the keyboard.

On the Studio, Screen Sharing and login items are not managed, because going headless is deferred. After a power
failure it starts by itself, then waits at FileVault for step 7's password. oMLX waits for its API key; see
[Local inference](#local-inference-mac-studio).

## CI

`.github/workflows/nix-checks.yml` runs on pull requests (stacked ones too), pushes to `main`, manual dispatch
and every Monday, with read-only `contents` permission. It never activates a machine.

1. **Evaluate** (`ubuntu-latest`): `nix flake check --all-systems --no-build`, then
   `.github/scripts/changed-checks.sh` lists the `checks.<system>.<host>` whose derivation differs from the base
   commit's: the PR's base branch, or the commit `main` was on before a push. A check with the same derivation
   builds exactly what it built before, so it is skipped. The Monday run and manual dispatch list every check.
2. **Build** each listed closure on a matching runner: `macos-latest` (ARM64) for `aarch64-darwin`, `ubuntu-latest`
   (x86_64) for `x86_64-linux`. Skipped when nothing is listed.
3. **Required checks** needs a successful evaluation and every required build. A skipped matrix
   passes only when empty. The informational MacBook build runs separately so a shortage of Mac
   runners for that job cannot block the rest. Studio and Linux builds remain required when changed.

### Deployment

The NixOS hosts run [comin](https://github.com/nlewo/comin), which builds `main` as it changes. Its `testing-<host>` branch is switched off, so nothing but `main` can reach a machine.

| Machine | When it deploys |
|---|---|
| MacBook | Never by itself: `rig switch` or `rig update` |
| Mac Studio | Never by itself: `rig update`, at the machine or over SSH (ADR 0001) |
| NAS | Sundays at 05:00, or sooner with `sudo comin confirmation accept` |
| Agent host | As soon as it is built |

`comin status` shows what is running and waiting.

### Remote agents (interim)

T3 Code and Claude Code run on the Mac Studio and the NAS, so agent sessions survive the MacBook losing its
connection. This is an interim step, decided on 2 December 2026, until the agent-host VM and devvm cells exist:
agents there run as `michielbruins` without a sandbox, and on the NAS that account is in `wheel` and `docker`.
Nix provides Node and Claude Code (`profiles/remote-agent.nix` on NixOS, `hosts/darwin/Mac-Studio.nix`), and the
first install of [Codex](#codex); T3 installs and updates itself. Once per machine, over SSH, after the change
is deployed:

```bash
claude                        # sign in to Claude with the subscription (opens a URL to finish in a browser)
codex login --device-auth     # sign in to Codex (prints a URL and a code to finish in a browser)
npx t3@latest up --headless   # install the T3 service, sign in with the URL and code it prints
```

Then on the MacBook, link it so agents there can work on it: `t3 environment link`, or Settings → Sharing &
access in T3 Code. Revoke a machine there, and stop its service with `systemctl --user stop t3code` (NAS) or
`sudo launchctl bootout system/org.nixos.t3code` (Mac Studio).

On the Mac Studio, `t3 up` installs a launchd agent, which starts only after a desktop login. With FileVault on
and no auto-login, it would not come back from a reboot while nobody is at the machine. Nix runs T3 there as a
system daemon instead (`launchd.daemons.t3code`), as the user, once FileVault is unlocked. After the first
deploy, once:

```bash
t3 service uninstall          # remove the launchd agent; the daemon takes over port 3773
claude setup-token            # a long-lived sign-in; the login keychain is locked without a desktop login
install -d -m 700 ~/.config/t3
(umask 077; cat > ~/.config/t3/claude-oauth-token)   # paste the token it printed, Enter, then Ctrl-D
sudo launchctl kickstart -k system/org.nixos.t3code
```

Both machines follow T3's nightly channel (since 6 December 2026); `t3 update` keeps to the channel of the
version it runs. On the NAS, `t3 update --yes` also restarts the service. On the Mac Studio it only downloads:
the daemon runs the most recently installed version from its next start, so restart it, without `sudo`:
`pkill -f '__service-launcher'` (launchd starts it again). To go back a version, `touch` that version's
directory under `~/.t3/runtime/versions` and restart. For a planned restart,
`sudo fdesetup authrestart` unlocks FileVault once, so the machine boots without anyone typing the password.
After a power failure it waits at FileVault: from the LAN, or the tailnet through the NAS's subnet route
(`ssh michielbruins@192.168.2.246`), the account password over SSH unlocks it.

Agent credentials (interim; the register is `docs/runbooks/interim-agent-access.md` in homelab-agent-platform).
On both machines, `~/.config/op/service-account-token` (mode 600) holds the token of the 1Password service
account `agent-interim`, which reads only the vault "Agent - interim". `agent-github-token` prints a
one-hour token of the GitHub App `mrbruins-agent`, the agent's own identity on GitHub, made from the App's
private key in that vault. Git uses it for `https://github.com`: on the NAS for every Git process
(`/etc/gitconfig`), on the Mac Studio only inside T3's agent sessions. For gh: `GH_TOKEN=$(agent-github-token) gh pr create ...`.
On the NAS the agent may run, without a password, exactly: `sudo comin confirmation accept`, `sudo comin suspend`,
`sudo comin resume`, `sudo comin fetch` and `sudo systemctl start nas-alert-monthly.service`.

### Alert triage account

On the NAS, the account `triage` (`hosts/nixos/nas/triage-agent.nix`) runs a second T3 server, whose agents
investigate SigNoz alerts unattended (`triage-alert` skill in `mrbruins/stacks`). They read text written by
outsiders, so the account is not in `docker` or `wheel` and its services can't see `/mnt` or the human's home. Its
only privilege is `sudo homelab-ctl`: container state and logs, read-only ClickHouse queries, and one restart per
listed container per six hours. The list is `/etc/nas/homelab-ctl-restartable`, root-owned and placed by hand from
`signoz/alerts/restartable.txt` in `mrbruins/stacks`; without it, every restart is refused.

Set it up once, after the deploy, as root: `machinectl shell triage@`, then

```bash
mkdir -p ~/.t3 && printf 'T3CODE_PORT=3774\nAGENT_GITHUB_APP_ITEM=op://Agent - triage/GitHub App\n' > ~/.t3/service.env
install -d -m 700 ~/.config/op
(umask 077; cat > ~/.config/op/service-account-token)   # token that reads only the vault "Agent - triage", then Ctrl-D
claude                        # sign in to Claude
npx t3@latest up --headless   # install and link the T3 server
```

Never give this account the `agent-interim` token: its vault also holds a LiteLLM key that can run commands in any
container through Dockhand.

### Codex

Every machine has OpenAI's Codex CLI, on its stable channel and outside the seven-day cooldown. Activation
installs it with OpenAI's installer when it is missing (`pkgs/codex-install.nix`), into
`~/.codex/packages/standalone`, linked from `~/.local/bin`. After that it changes only when you update it: with
T3 Code's update button, `codex update`, or `rig update` on a Mac.

On the NAS, T3 finds Codex only after its service has restarted once since the deploy that added it:
`systemctl --user restart t3code`.

### Rex on the NAS

The NAS runs a personal [Rex](https://www.superlogical.com/rex) server for `michielbruins`
(`hosts/nixos/nas/rex.nix`), from Superlogical's own flake, the `rex` input. It is a systemd user service,
started at boot by lingering, and listens only on its Unix socket. Clients reach it over SSH: in the Rex app,
add the host `ssh://michielbruins@nas` (or its tailnet name). Its sessions run as that account and outlive
any client. A deploy installs a new Rex but leaves the running server alone, so sessions survive; switch to
the new version when convenient with `systemctl --user restart rex`, which ends every session. Logs:
`journalctl --user -u rex`.

### Obscura for public webpages

The MacBook, Mac Studio and NAS install [Obscura](https://github.com/h4ckf0r0day/obscura)
from its standard release. After activating a generation with Obscura, update any
local fallback instructions that use `~/.local/bin/obscura` to call the system package:

```sh
/run/current-system/sw/bin/obscura fetch --timeout 12 --dump markdown "<URL>"
```

Use the fallback when the usual reader cannot retrieve a public page. Stop and report
access denials, robots restrictions, rate limits, challenges or login requirements.

### Ardia for blocked sites

Agents use the [Ardia](https://ardia.dev) browser to read sites that block their own fetches, such as Reddit.
Both Macs install its cask. On the NAS, the systemd user service `ardia-headless` (`hosts/nixos/nas/ardia.nix`)
runs it headless, with a normal Chrome user agent and a persistent profile in `~/.local/share/ardia-headless`.
It listens only on DevTools port 9222 on loopback. T3's agent sessions get `ARDIA_PORT=9222`, so
`ardia-cli browse open <url> --read` works there. The skill `blocked-sites` in `~/.claude/skills` and
`~/.agents/skills` tells them when to use it. Reddit shows a challenge on the first visit; reading the page again
about ten seconds later gets the content, and the profile keeps the cookie. T3 picks up `ARDIA_PORT` only after
`systemctl --user restart t3code`. Logs: `journalctl --user -u ardia-headless`.

The macOS app has no headless mode, so on a Mac agents can use Ardia only while someone is logged in to the
desktop, and after a person installs **Command Line** in Settings › Plugins and turns it on. The Studio's
T3 starts before login, so its agents cannot use Ardia until then.

`pkgs/ardia.nix` is upstream's `nix/package.nix` with the release pinned, not a flake input, so the weekly
update leaves it alone. To update Ardia on the NAS, copy `version` and `hash` from upstream's
`nix/stable.json`, and keep the user agent's Chrome version in step. The casks update themselves.

### Local inference (Mac Studio)

The Mac Studio serves local models to LiteLLM on the NAS with [oMLX](https://github.com/jundot/omlx)
(docs/adr/0004-omlx-on-the-mac-studio.md). Homebrew installs it from the `omlx-tap` input, and the launchd
daemon `org.nixos.omlx` runs it on port 8000. The pf anchor `com.apple/omlx` admits only the NAS
(`192.168.2.20`) and loopback to that port. oMLX serves every model in `~/.omlx/models`, and keeps reusable prompt
prefixes in `~/.omlx/cache`, up to 100 GB. Logs go to `~/Library/Logs/omlx.log`.

Homebrew's Python bottle needs the Xcode Command Line Tools, so install them first. Without them, `rig update`
leaves oMLX uninstalled and the log says `/opt/homebrew/bin/omlx: No such file or directory`. Over SSH, without a
desktop login:

```bash
sudo touch /tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
softwareupdate -l | grep 'Label: Command Line Tools'   # note the label
sudo softwareupdate -i '<label>'
sudo rm /tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress
```

For a fresh install without custom kernels, run `brew install jundot/omlx/omlx` interactively
after activation sets up the tap, and answer the confirmation prompt. Upgrading an existing
oMLX install skips that prompt.

Once per machine, after the change is deployed:

1. Make an API key for oMLX, for example with `openssl rand -hex 32`, and save it in 1Password.
2. On the Studio, put the key in `~/.config/omlx/api-key`, then restart the daemon:
   `(umask 077; mkdir -p ~/.config/omlx; pbpaste > ~/.config/omlx/api-key)`, then
   `sudo launchctl kickstart -k system/org.nixos.omlx`.
3. Add a model, for example
   `uvx --from huggingface_hub hf download mlx-community/Qwen4-35B-A3B-4bit --local-dir ~/.omlx/models/Qwen4-35B-A3B-4bit`.
4. In LiteLLM, add the model as an OpenAI-compatible model `openai/<directory name>`. Its API base is
   `http://<Studio LAN address>:8000/v1` and its API key is the oMLX key. The NAS cannot open connections to the
   Studio over the tailnet, so use the LAN address, and give the Studio a DHCP reservation.

`curl -H "Authorization: Bearer $(cat ~/.config/omlx/api-key)" http://127.0.0.1:8000/v1/models` on the Studio
lists what oMLX serves. The admin dashboard is at `http://127.0.0.1:8000/admin`, and uses the same key.

To upgrade oMLX, move `omlx-tap` in `flake.nix` to the commit that bumps the formula (`formula: bump to …`).
After the merge, `rig update` runs `brew upgrade`. pip installs the newest dependencies then, so check that
oMLX answers afterwards.

### Updates

`.github/workflows/update-lock.yml` opens a pull request every Monday that moves each branch-tracking input to
the newest revision that has been public for seven days. By default click *Approve workflows
to run* to start CI. To remove that step, install a dedicated GitHub App on this repository alone
with contents and pull requests read/write. Set the Actions secret `LOCK_APP_PRIVATE_KEY` first,
then the repository variable `LOCK_APP_CLIENT_ID`. Leave the multi-repository agent key off CI.
The weekly workflow uses the installation token for both the push and PR. Clear the variable
to return to the workflow token. Either way, GitHub still requires a review and passing checks
before auto-merge. Run
it by hand with `gh workflow run update-lock.yml`. Inputs pinned to a version stay put until a person moves
them: `determinate` (together with `apps/aarch64-darwin/bootstrap`), `homebrew-brew`, `comin`, `disko` and
`rex` (Superlogical's stable channel, not on GitHub) and `omlx-tap` (see
[Local inference](#local-inference-mac-studio)). To skip the
cooldown for an urgent fix, run `nix flake update <input>` on a branch.

Actions are pinned to full commit SHAs. This repository is public, so standard hosted runners (including
ARM macOS) are free. If it becomes private, runs consume the plan's included minutes, macOS at a 10x
multiplier.

## Prerequisites (day-to-day)

- [Determinate Nix](https://github.com/DeterminateSystems/nix-installer) with flakes enabled
- 1Password with its SSH agent on, to push to GitHub; building and activating need no secret

## Usage

### macOS

```bash
rig plan [full-commit]    # compare the clean checkout to the running system offline
rig build                 # build this Mac from the checkout, change nothing
rig switch                # build and activate the checkout, whatever branch it is on
rig update                # pull main, switch, update Homebrew and exempt tools, show drift
rig drift                 # what is installed or running but not declared
rig env go                # use a language devshell in this project, through direnv
rig docker                # start the Docker VM, creating it the first time (docs/docker.md)
rig link                  # link the private dotfiles, cloning them first
rig try ffmpeg            # a shell with a package, without installing it
rig rollback previous     # or a generation number; without one it lists them and asks
rig pin                   # keep the running system as known-good (GC root, last two)
rig settings diff         # macOS settings, see below
```

`rig plan` reports the local commit and the running and desired store paths. It does not fetch,
build or activate. For a rollout, verify the upstream commit separately and supply its full SHA.
Use the intended checkout (on Studio, clean `main`). A matching system path needs no new generation.
If the target differs, a local `rig build` makes the closure diff available on the next plan.
Missing offline inputs mean the plan is unknown. Homebrew and first-launch state are separate.

Before `rig` is installed, use `nix run .#rig -- switch`. Try a change with `rig switch` on a branch, then open
a PR; you do not have to wait for CI (ADR 0001).

**Break glass (no GitHub, no network):** `rig rollback previous` needs neither. If `rig` itself is broken, run
`~/.nixos-config/apps/aarch64-darwin/rollback previous`. Rolling back re-activates a retained
generation without building anything. Homebrew and macOS changes are not reverted.

### macOS settings

System Settings and selected app preferences are captured from a running Mac into `settings/` and applied
back with a separate command. Nothing here is a nix-darwin or Home Manager module: `rig switch` never
writes these settings, so changing one in System Settings is not undone by the next switch. The repo is
the record for bootstrapping a Mac, or for an app installed later.

```bash
# Record this Mac's settings into the checkout (refuses on main or with uncommitted settings/)
rig settings capture      # --ui: also read settings macOS doesn't store (opens System Settings)
                                      # --snapshots: also menu bar layout and wallpaper
git diff -- settings                  # review, then commit and open a PR

# What differs between this Mac and the checkout; writes nothing
rig settings diff

# Apply the committed settings: everything, one part of System Settings, or one app
rig settings apply --dry-run
rig settings apply
rig settings apply --only applications.systemSettings.trackpad
rig settings apply --only com.surteesstudios.Bartender

# Find the preference keys a setting writes (Ctrl-C to stop)
rig settings watch com.surteesstudios.Bartender
```

The commands pick the host from the Mac's `LocalHostName`; pass `--host <name>` to override it.

- **System Settings** go through [nix-plist-manager](https://github.com/sushydev/nix-plist-manager), a
  pinned flake input with typed options per System Settings pane. Capture leaves out settings at the macOS
  default and the paths in `settings/ignore.txt`. The Dock's apps are in that list, because
  `modules/darwin/dock` sets them on every switch. Apply writes only the captured settings, uses `sudo`
  for the system-wide ones (firewall, power, sharing), and restarts Dock, Finder and other processes as
  needed. Key repeat and trackpad gestures take effect after logging out.
- **Apps** are listed in `settings/apps/manifest` with the exact top-level keys to keep. Whole
  preference domains are never captured, since they hold licence keys, window positions and network
  names, and this repository is public. Apply skips apps that aren't installed, and quits and reopens a
  running app around the write.
- nix-plist-manager is verified on the macOS build its defaults were recorded on (26A428). After a major
  macOS upgrade, check `settings-diff` before applying, and update the input on its own
  (`nix flake update nix-plist-manager`).

#### What apply-settings cannot restore

macOS keeps these outside the preferences system, or behind privacy protection, so set them by hand on a
new Mac:

- Privacy & Security permissions (TCC): Accessibility, Full Disk Access, Screen Recording, Camera,
  Microphone and Automation, per app
- FileVault
- Apple Account and iCloud sign-in, and iCloud sync choices
- Screen Time
- Wallpaper, unless captured with `--snapshots`
- Preferences of sandboxed apps whose container the terminal can't read (DeskPad, for example), unless
  the terminal has Full Disk Access
- Raycast, whose settings live in its own encrypted database: use Raycast's *Export Settings & Data*

### Build or evaluate a host without activating

```bash
nix build .#checks.aarch64-darwin.Mac-Studio
nix eval --raw .#nixosConfigurations.agent-host.config.system.build.toplevel.drvPath
nix flake check --all-systems --no-build
```

Building `x86_64-linux` on a Mac needs a remote Linux builder.

### Dev shells

`devshells/` holds language tools (`go`, `node22`) for projects that do not bring their own. `rig env go` in a
project writes an `.envrc` that only your clone ignores, so forks of other people's projects stay clean. In VS
Code, the *direnv* extension (`mkhl.direnv`) makes editors use the same tools. The default shell is for working
on this repository.

Provides `bash` and `git`:

```bash
nix develop
```

## Shell (ZSH)

ZSH is the default interactive shell. It is configured entirely through [Home Manager](https://github.com/nix-community/home-manager)'s `programs.zsh` option — no manual `.zshrc` required.

| Layer | File | Purpose |
|---|---|---|
| Core (shared) | `profiles/cli/programs.nix` | ZSH enable, aliases, init script, integrations |
| macOS additions | `modules/darwin/home-manager.nix` | Login shell, `truenas-docker` alias |
| Shared system | `modules/shared/shell.nix` | System-level `programs.zsh.enable` |

### Initialization

The `initContent` block (prepended to `.zshrc`) handles:

- **Nix daemon**: Sources `/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh` when present (needed on non-NixOS machines)
- **PATH extensions**: `~/.pnpm-packages/bin`, `~/.npm-packages/bin`, `~/bin`, `~/.local/share/bin`, `~/.local/bin`
- **`HISTIGNORE`**: Filters `pwd`, `ls`, and `cd` from history
- **`shell()` function**: Shorthand for `nix-shell '<nixpkgs>' -A <package>`

### Aliases

| Alias | Expands to | Notes |
|---|---|---|
| `ls` | `eza -ha --icons --git …` | Hidden files, icons, git status |
| `lz` | `eza --icons --git …` | No hidden files |
| `l` | `eza -lbhF -a --icons …` | Long format |
| `ll` | `eza -lah --icons …` | Long, all files |
| `llm` | `eza -lah … --sort=modified` | Sorted by modification time |
| `la` | `eza -lbhHigUmuSa …` | Extended metadata |
| `lx` | `eza -lbhHigUmuSa@ …` | Extended metadata + xattrs |
| `tree` | `eza --tree` | Directory tree |
| `man` | `batman` | Man pages via bat |
| `search` | `rg -p --glob '!node_modules/*'` | Ripgrep, node_modules excluded |
| `..` … `......` | `z ..` … `z ../../../../..` | Zoxide-backed traversal |

### Integrations

- **[zoxide](https://github.com/ajeetdsouza/zoxide)** — smart `cd` replacement; enabled with `enableZshIntegration = true`, invoked with `z`
- **[bat](https://github.com/sharkdp/bat)** + bat-extras — replaces `man`; includes `batdiff`, `batman`, `batwatch`, `prettybat`, `batpipe`

### macOS-specific additions

Defined in `modules/darwin/home-manager.nix`:

- Shell is set to `pkgs.zsh` in `users.users.${user}`
- Extra alias: `truenas-docker`, the Docker CLI on the NAS

## Adding Packages

| What | Where |
|---|---|
| CLI tool for every machine | `profiles/cli/packages.nix` |
| Runtime or desktop tool for the MacBook | `profiles/workstation/packages.nix` |
| Language server for an agent's LSP plugin | `profiles/language-servers.nix` |
| macOS GUI app (Homebrew cask) | `modules/darwin/casks.nix` |
| Custom derivation / fork | New file in `overlays/` |

## Dotfiles

| Kind | Where | Edited |
|---|---|---|
| Generated | this repository: shell, Git, SSH, tmux, vim, npm, Bun, uv | here, then `rig switch` |
| Linked | the private `dotfiles` repository: Claude, OpenCode, Kilo, work identity | in place, by you or the app |
| Own sync | VS Code Settings Sync, Raycast | in the app |

Histories, sessions, caches and tokens are never dotfiles.

## Secrets

Secrets live only in 1Password, never in this repository or in a Nix store path. Nothing declared here needs
one to build or activate.
