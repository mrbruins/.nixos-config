{ pkgs }:

# The triage account reaches containers only through homelab-ctl, and that
# refuses everything outside its list.
pkgs.testers.runNixOSTest {
  name = "triage-agent";

  nodes.nas = {
    imports = [ ../hosts/nixos/nas/triage-agent.nix ];
    virtualisation.docker.enable = true;
    environment.systemPackages = [ pkgs.docker ];
    environment.etc."test-image".source = pkgs.dockerTools.buildImage {
      name = "sleeper";
      tag = "latest";
      copyToRoot = pkgs.pkgsStatic.busybox;
      config.Cmd = [
        "/bin/sleep"
        "infinity"
      ];
    };
  };

  testScript = ''
    nas.wait_for_unit("docker.service")
    nas.succeed("docker load < /etc/test-image")
    for name in ["plex", "traefik"]:
        nas.succeed(f"docker run --detach --stop-timeout 1 --name {name} --env SECRET=hunter2 sleeper")

    def triage(command):
        return f"su - triage -c '{command}'"

    ctl = "sudo -n homelab-ctl"

    with subtest("no Docker access and no other sudo"):
        nas.fail(triage("docker ps"))
        nas.fail(triage("sudo -n true"))
        nas.fail(triage("sudo -n docker ps"))

    with subtest("reads state without the environment"):
        assert "traefik" in nas.succeed(triage(f"{ctl} ps"))
        state = nas.succeed(triage(f"{ctl} state traefik"))
        assert "status=running" in state and "hunter2" not in state

    with subtest("without a list it refuses every restart"):
        nas.fail(triage(f"{ctl} restart plex"))
        nas.fail(triage(f"{ctl} allowed"))

    nas.succeed("mkdir -p /etc/nas && echo plex > /etc/nas/homelab-ctl-restartable")

    with subtest("refuses containers outside the list, and odd names"):
        nas.fail(triage("echo traefik >> /etc/nas/homelab-ctl-restartable"))
        nas.fail(triage(f"{ctl} restart traefik"))
        nas.fail(triage(f"{ctl} restart"))
        nas.fail(triage(f"{ctl} restart --help"))
        nas.fail(triage(f"{ctl} restart pl.x"))
        nas.fail(triage(f"{ctl} logs --follow"))

    with subtest("restarts a listed container once"):
        started = "docker inspect --format '{{.State.StartedAt}}' plex"
        before = nas.succeed(started)
        nas.succeed(triage(f"{ctl} restart plex"))
        assert before != nas.succeed(started)
        nas.fail(triage(f"{ctl} restart plex"))

    with subtest("the user manager cannot see the pools or the human's home"):
        nas.succeed("mkdir -p /mnt/Max && echo secret > /mnt/Max/file && chmod -R a+rX /mnt")
        nas.wait_for_unit("user@3010.service")
        nas.succeed("systemctl restart user@3010.service")
        nas.fail("systemd-run --machine=triage@.host --user --wait --pipe cat /mnt/Max/file")
        nas.succeed("systemd-run --machine=triage@.host --user --wait --pipe /run/wrappers/bin/sudo -n homelab-ctl ps")
  '';
}
