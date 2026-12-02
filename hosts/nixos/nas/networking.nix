_:

{
  networking = {
    hostName = "nas";
    useDHCP = false;
    # The router, not AdGuard: the NAS must resolve names before its containers run.
    nameservers = [ "192.168.2.1" ];

    # Bridged traffic of the Home Assistant VM. Docker sets the FORWARD policy
    # to DROP, which can also catch it.
    firewall = {
      # The tailnet's way into the LAN and out to the internet (see services.tailscale below).
      extraCommands = ''
        iptables -I FORWARD -i br0 -o br0 -j ACCEPT
        iptables -I FORWARD -i tailscale0 -o br0 -j ACCEPT
        iptables -I FORWARD -i br0 -o tailscale0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
        # The ACCEPT above comes before Tailscale's ts-forward chain, which marks
        # tailnet traffic for its own masquerade. Without this, LAN hosts see a
        # 100.x source and reply through the router, so only the NAS answers.
        iptables -t nat -A POSTROUTING -s 100.64.0.0/10 -o br0 -j MASQUERADE
      '';
      extraStopCommands = ''
        iptables -D FORWARD -i br0 -o br0 -j ACCEPT 2>/dev/null || true
        iptables -D FORWARD -i tailscale0 -o br0 -j ACCEPT 2>/dev/null || true
        iptables -D FORWARD -i br0 -o tailscale0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || true
        iptables -t nat -D POSTROUTING -s 100.64.0.0/10 -o br0 -j MASQUERADE 2>/dev/null || true
      '';

      # Containers on Traefik's own network (cloudflared, for one) reach it at
      # 192.168.2.20 through docker-proxy, which this firewall sees as input
      # from a Docker bridge. The LAN is DNATed by Docker and never gets here.
      interfaces."br-+".allowedTCPPorts = [
        80
        443
      ];
    };
  };

  # The NAS routes the home LAN for the tailnet and offers itself as an exit
  # node, replacing the ts-truenas container. The tailnet policy auto-approves
  # both for tag:server (homelab-agent-platform, policy/tailnet.hujson).
  services.tailscale = {
    useRoutingFeatures = "server";
    extraSetFlags = [
      "--advertise-routes=192.168.2.0/24"
      "--advertise-exit-node"
    ];
  };

  # AdGuard binds port 53 on every address.
  services.resolved.enable = false;

  systemd.network = {
    enable = true;
    wait-online.extraArgs = [ "--interface=br0" ];

    netdevs."10-br0".netdevConfig = {
      Kind = "bridge";
      Name = "br0";
    };

    networks = {
      "10-enp4s0" = {
        matchConfig.Name = "enp4s0";
        networkConfig.Bridge = "br0";
      };
      "20-br0" = {
        matchConfig.Name = "br0";
        address = [ "192.168.2.20/24" ];
        gateway = [ "192.168.2.1" ];
        networkConfig.IPv6AcceptRA = true;
        # Keeps the fixed ::20 address under whatever prefix the router announces.
        ipv6AcceptRAConfig.Token = "static:::20";
      };
    };
  };
}
