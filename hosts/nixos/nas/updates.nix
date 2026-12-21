{ config, ... }:

# comin builds main as it changes, but the NAS switches only in this window.
# To deploy sooner: sudo comin confirmation accept
{
  services.comin.deployConfirmer.mode = "manual";

  systemd = {
    # comin keeps the generation waiting for this window alive with a symlink in
    # its state folder, which Nix does not scan, so the weekly GC (Monday 00:00)
    # deleted a generation built on a Sunday evening before it could deploy.
    # Linked from gcroots, Nix follows it as an indirect root.
    tmpfiles.rules = [
      "L+ /nix/var/nix/gcroots/comin-last-built-generation - - - - /var/lib/comin/gcroots/last-built-generation"
    ];

    services.comin-window = {
      description = "Deploy the built configuration";
      requires = [ "comin.service" ];
      after = [ "comin.service" ];
      serviceConfig.Type = "oneshot";
      path = [ config.services.comin.package ];
      script = "comin confirmation accept";
      onFailure = [ "nas-alert@%n.service" ];
    };
    timers.comin-window = {
      wantedBy = [ "timers.target" ];
      timerConfig.OnCalendar = "Sun 05:00";
    };
  };
}
