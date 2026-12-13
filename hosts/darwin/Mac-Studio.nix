{ lib, pkgs, ... }:

let
  user = "michielbruins";
  # programs._1password below installs op at /usr/local/bin.
  agentGithubToken = import ../../modules/shared/agent-github-token.nix {
    inherit pkgs;
    op = "/usr/local/bin/op";
  };
in

# Mac Studio (M1 Max, 64 GB): serves local inference, behind LiteLLM later.
#
# Deliberately minimal. Not included here, compared with the MacBook:
# - Homebrew / nix-homebrew, casks and Mac App Store apps.
# - Dock, trackpad, keyboard and Touch ID settings.
# - The workstation profile.
#
# Going headless is deferred, so Screen Sharing and login items stay under human
# control. So do FileVault, SIP and Gatekeeper, which must stay on.
{
  imports = [
    ../../modules/darwin/base.nix
    ../../profiles/language-servers.nix
  ];

  networking.hostName = "Mac-Studio";

  # A sleeping Mac serves nothing: no SSH or Ollama. The displays may
  # still sleep. After a power failure it starts, but waits at FileVault.
  power = {
    restartAfterPowerFailure = true;
    sleep.computer = "never";
  };

  # Claude Code and Node for T3 Code (interim remote agents; see the README).
  environment.systemPackages = [
    pkgs.ollama
    pkgs.claude-code
    (pkgs.callPackage ../../pkgs/nodejs.nix { })
    agentGithubToken
  ];

  programs._1password.enable = true;

  # The app is there for the QR sign-in and the SSH agent. It updates itself, so
  # Nix only puts it there the first time. programs._1password-gui would replace
  # it on every activation, which macOS refuses over SSH (App Management).
  system.activationScripts.applications.text = lib.mkAfter ''
    if [[ ! -e /Applications/1Password.app ]]; then
      echo "installing 1Password..." >&2
      /usr/bin/ditto ${pkgs._1password-gui}/Applications/1Password.app /Applications/1Password.app
      /usr/sbin/chown -R ${user}:staff /Applications/1Password.app
      /bin/chmod -R u+w /Applications/1Password.app
    fi
  '';

  services = {
    # Remote Login with keys only. After a cold boot macOS still accepts the
    # account password over SSH, once, to unlock FileVault: this configuration
    # is on the locked volume (apple_ssh_and_filevault(7)).
    openssh = {
      enable = true;
      extraConfig = ''
        PasswordAuthentication no
        KbdInteractiveAuthentication no
        PermitRootLogin no
        AllowUsers ${user}
      '';
    };

    # A system daemon, so the tailnet works before anyone logs in.
    tailscale.enable = true;
  };

  # Loopback only: LiteLLM access needs a firewall rule that admits only the
  # NAS, which is not designed yet. No models are declared.
  launchd.daemons.ollama = {
    command = "${pkgs.ollama}/bin/ollama serve";
    serviceConfig = {
      UserName = user;
      KeepAlive = true;
      RunAtLoad = true;
      EnvironmentVariables = {
        HOME = "/Users/${user}";
        OLLAMA_HOST = "127.0.0.1:11434";
      };
      StandardOutPath = "/Users/${user}/Library/Logs/ollama.log";
      StandardErrorPath = "/Users/${user}/Library/Logs/ollama.log";
    };
  };

  # T3 Code as a system daemon running as the user, so it starts once FileVault
  # is unlocked, without a desktop login. `t3 up` installs a launchd *agent*,
  # which waits for a GUI login: remove it with `t3 service uninstall`.
  # `t3 update` still downloads new versions, but only marks one active for a
  # service it installed itself. This wrapper runs the most recently installed
  # version instead, so restart the daemon after an update (see the README).
  # Claude Code keeps its sign-in in the login keychain, which stays locked
  # without a desktop login; a token from `claude setup-token` in
  # ~/.config/t3/claude-oauth-token (mode 600) is used instead when present.
  launchd.daemons.t3code = {
    script = ''
      set -eu
      home=/Users/${user}
      v=$(/bin/ls -t "$home/.t3/runtime/versions" | /usr/bin/head -n 1)
      token="$home/.config/t3/claude-oauth-token"
      if [ -r "$token" ]; then
        CLAUDE_CODE_OAUTH_TOKEN=$(cat "$token")
        export CLAUDE_CODE_OAUTH_TOKEN
      fi
      exec "$home/.t3/runtime/versions/$v/t3" __service-launcher
    '';
    serviceConfig = {
      UserName = user;
      GroupName = "staff";
      KeepAlive = true;
      RunAtLoad = true;
      ThrottleInterval = 5;
      ExitTimeOut = 90;
      ProcessType = "Interactive";
      WorkingDirectory = "/Users/${user}";
      EnvironmentVariables = {
        HOME = "/Users/${user}";
        USER = user;
        T3CODE_HOME = "/Users/${user}/.t3";
        # Git in agent sessions pushes to GitHub with the agent's own token
        # (interim grant A2); the human's own shells keep their SSH key.
        GIT_CONFIG_COUNT = "1";
        GIT_CONFIG_KEY_0 = "credential.https://github.com.helper";
        GIT_CONFIG_VALUE_0 = "!f() { test \"$1\" = get && echo username=x-access-token && echo password=$(${agentGithubToken}/bin/agent-github-token); }; f";
        PATH = lib.concatStringsSep ":" [
          "/etc/profiles/per-user/${user}/bin"
          "/run/current-system/sw/bin"
          "/nix/var/nix/profiles/default/bin"
          "/Users/${user}/.local/bin"
          "/usr/bin"
          "/bin"
          "/usr/sbin"
          "/sbin"
        ];
      };
      StandardOutPath = "/Users/${user}/.t3/userdata/logs/boot-service.log";
      StandardErrorPath = "/Users/${user}/.t3/userdata/logs/boot-service.log";
    };
  };

  users.users.${user} = {
    name = user;
    home = "/Users/${user}";
    shell = pkgs.zsh;
    # Private key in 1Password.
    openssh.authorizedKeys.keys = [
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDOp28HbDC8fXvje0Vna4Qp11HGRg87vxJDnrfDqRKGP58rw0fbHgdhcFRevEQOL/RkU/iZfmc4h2kfz0zsw4UeXOs392t6NH5hJzlmCc4x5zu8Qri3CWQQRxwT3ShwaVHjrFTWQR2hw2jpN6HZOk/ZG8E5gBsQXVnd5EoL9l87FGm39eH8Lbns3e/ZA2B8uvYRPaDbCJQWAZKp6xLXUHmu058ABTHq+M2rKzA71DA2YEyIviMBUhHw5TWFyarhpFaJhcMdmCHBBMYNdS4hpf9OL/LWtbQVQXa0LlyZ91NpDA6cTpQRgJvwa1JRH8/4Lor/ecM3+6FzsOwGXTnQ+bG2Ta+8F7yj551NSgyuHzodUNKtq0Gl/ALpd3cit6FCvRS6E65MlbsFTw7OPWNCWotUnxGP7zM/JsiiF58WrHPk6zJvHbz3vypZ62+eUktTL8IT72VpiZSm8SAClE9lMgCthNdnNGStX6Sed7fiusGBf0UaqV+Nntg/z5+hzhAMg1k="
    ];
  };

  home-manager = {
    useGlobalPkgs = true;
    backupFileExtension = "backup";
    users.${user} = {
      imports = [ ../../profiles/cli ];

      home.stateVersion = "26.05";
      home.enableNixpkgsReleaseCheck = false;
      manual.manpages.enable = false;
    };
  };
}
