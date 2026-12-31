{ pkgs, ... }:

# The account that investigates homelab alerts unattended (mrbruins/stacks,
# .claude/skills/triage-alert). It reads logs written by outsiders, so unlike
# michielbruins it is not in `docker` or `wheel`: everything it can do to a
# container goes through homelab-ctl, which only restarts what is listed in
# /etc/nas/homelab-ctl-restartable. That file is root-owned and placed by hand,
# because this repository is public; without it, every restart is refused.
let
  user = "triage";

  homelab-ctl = pkgs.writeShellApplication {
    name = "homelab-ctl";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.docker-client
      pkgs.gnugrep
      pkgs.util-linux
    ];
    text = ''
      allowed=/etc/nas/homelab-ctl-restartable
      state=/var/lib/homelab-ctl
      cooldown=$((6 * 60 * 60))

      die() { echo "homelab-ctl: $*" >&2; exit 1; }
      container() {
        [[ "''${1:-}" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]] || die "invalid container name"
      }

      case "''${1:-help}" in
        allowed)
          [[ -r "$allowed" ]] || die "$allowed is missing, so nothing may be restarted"
          cat "$allowed"
          ;;
        ps)
          docker ps --all --format 'table {{.Names}}\t{{.Status}}\t{{.Image}}'
          ;;
        # A fixed format: the environment holds secrets.
        state)
          container "''${2:-}"
          docker inspect --type container --format \
            'status={{.State.Status}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}} restarts={{.RestartCount}} started={{.State.StartedAt}} finished={{.State.FinishedAt}} image={{.Config.Image}} error={{.State.Error}}' \
            "$2"
          ;;
        logs)
          container "''${2:-}"
          minutes="''${3:-30}"
          [[ "$minutes" =~ ^[0-9]{1,5}$ ]] || die "minutes must be a number"
          docker logs --timestamps --since "''${minutes}m" --tail 2000 "$2" 2>&1
          ;;
        # Read-only SQL on stdin, against the SigNoz ClickHouse.
        query)
          docker exec --interactive signoz-telemetrystore-clickhouse-0-0 \
            clickhouse-client --readonly 1 --max_execution_time 60 --format TSV
          ;;
        restart)
          container "''${2:-}"
          grep --quiet --line-regexp --fixed-strings -- "$2" "$allowed" 2> /dev/null ||
            die "$2 may not be restarted without the human"
          mkdir -p "$state"
          exec 9> "$state/lock"
          flock 9
          stamp="$state/$2"
          if [[ -e "$stamp" ]]; then
            age=$(($(date +%s) - $(stat --format %Y "$stamp")))
            ((age >= cooldown)) || die "$2 was already restarted $((age / 60)) minutes ago, limit is once per 6 hours"
          fi
          # Stamped first, so a failing restart counts too.
          touch "$stamp"
          logger --tag homelab-ctl "restart $2, requested by ''${SUDO_USER:-root}"
          docker restart "$2"
          ;;
        *)
          cat <<'USAGE'
      homelab-ctl allowed                    containers that may be restarted
      homelab-ctl ps                         all containers and their status
      homelab-ctl state <container>          exit code, restart count, times
      homelab-ctl logs <container> [minutes] last lines, 30 minutes by default
      homelab-ctl query                      read-only ClickHouse SQL on stdin
      homelab-ctl restart <container>        once per container per 6 hours
      USAGE
          ;;
      esac
    '';
  };
in
{
  environment.systemPackages = [ homelab-ctl ];

  users.groups.${user}.gid = 3010;
  users.users.${user} = {
    description = "Unattended alert triage";
    isNormalUser = true;
    uid = 3010;
    group = user;
    # Its own T3 server (a systemd user service) starts at boot.
    linger = true;
  };

  # The pools hold configuration files with secrets. Hide them from everything
  # the user manager starts, which includes T3 and its agents.
  systemd.services."user@3010" = {
    overrideStrategy = "asDropin";
    serviceConfig.InaccessiblePaths = [
      "-/mnt"
      "-/home/michielbruins"
    ];
  };

  security.sudo.extraRules = [
    {
      users = [ user ];
      commands = [
        {
          command = "/run/current-system/sw/bin/homelab-ctl";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];
}
