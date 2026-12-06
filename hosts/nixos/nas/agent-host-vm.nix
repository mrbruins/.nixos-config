{ pkgs, ... }:

let
  # Phase 7 (homelab-agent-platform): the agent-host VM. Declared, not started:
  # nothing runs until the human creates the zvol and starts the unit
  # (see the README). Sizes follow docs/inventory/nas-capacity-2026-12-06.md:
  # memory is the NAS's constraint, so the VM starts at 16 GiB.
  memoryMiB = 16384;
  vcpus = 8; # logical threads, not cores

  # Its own NAT network, not the LAN bridge: on br0 the VM would reach every
  # container port Docker publishes. The firewall rules below also keep it off
  # the LAN, the NAS's own addresses, the tailnet and Docker's networks; it gets
  # the internet and nothing else. Tailscale inside the VM (tag:agent-host)
  # grants anything more, through the tailnet policy.
  network = pkgs.writeText "agent-host-net.xml" ''
    <network>
      <name>agent-host</name>
      <forward mode='nat'/>
      <bridge name='virbr-agent' stp='on' delay='0'/>
      <ip address='10.77.0.1' netmask='255.255.255.0'>
        <dhcp>
          <range start='10.77.0.10' end='10.77.0.20'/>
        </dhcp>
      </ip>
    </network>
  '';

  domain = pkgs.writeText "agent-host.xml" ''
    <domain type='kvm'>
      <name>agent-host</name>
      <uuid>5c0f6a64-6f0a-4c1e-9a3e-0d2b7a4e7f31</uuid>
      <title>NixOS agent host (devvm cells, remote T3)</title>
      <memory unit='MiB'>${toString memoryMiB}</memory>
      <vcpu placement='static'>${toString vcpus}</vcpu>
      <os firmware='efi'>
        <type arch='x86_64' machine='q35'>hvm</type>
        <firmware>
          <feature enabled='no' name='secure-boot'/>
        </firmware>
      </os>
      <features>
        <acpi/>
        <apic/>
      </features>
      <!-- Nested KVM for the devvm cells needs the host's CPU features. -->
      <cpu mode='host-passthrough' check='none' migratable='off'/>
      <clock offset='utc'/>
      <on_poweroff>destroy</on_poweroff>
      <on_reboot>restart</on_reboot>
      <on_crash>restart</on_crash>
      <devices>
        <disk type='block' device='disk'>
          <driver name='qemu' type='raw' cache='none' io='threads' discard='unmap'/>
          <source dev='/dev/zvol/Max/VMs/agent-host'/>
          <target dev='vda' bus='virtio'/>
          <boot order='1'/>
        </disk>
        <interface type='network'>
          <source network='agent-host'/>
          <model type='virtio'/>
        </interface>
        <serial type='pty'/>
        <console type='pty'>
          <target type='serial' port='0'/>
        </console>
        <channel type='unix'>
          <target type='virtio' name='org.qemu.guest_agent.0'/>
        </channel>
        <memballoon model='virtio'/>
        <rng model='virtio'>
          <backend model='random'>/dev/urandom</backend>
        </rng>
      </devices>
    </domain>
  '';
in
{
  # Before NAT, connection tracking and Docker's DNAT: from the VM's bridge,
  # drop anything addressed to the LAN, the tailnet, Docker's networks or the
  # NAS's public IPv6. DHCP and DNS go to 10.77.0.1, which stays reachable.
  networking.firewall = {
    extraCommands = ''
      for net in 192.168.2.0/24 100.64.0.0/10 172.16.0.0/12; do
        iptables -t raw -A PREROUTING -i virbr-agent -d "$net" -j DROP
      done
      ip6tables -t raw -A PREROUTING -i virbr-agent -j DROP
    '';
    extraStopCommands = ''
      for net in 192.168.2.0/24 100.64.0.0/10 172.16.0.0/12; do
        iptables -t raw -D PREROUTING -i virbr-agent -d "$net" -j DROP 2>/dev/null || true
      done
      ip6tables -t raw -D PREROUTING -i virbr-agent -j DROP 2>/dev/null || true
    '';
    interfaces.virbr-agent = {
      allowedUDPPorts = [
        53
        67
      ];
      allowedTCPPorts = [ 53 ];
    };
  };

  # Not wanted by any target: the human starts it once the zvol exists,
  # `systemctl start agent-host-vm`, and enables it after the first install.
  systemd.services.agent-host-vm = {
    description = "NixOS agent-host virtual machine (phase 7)";
    requires = [ "libvirtd.service" ];
    after = [
      "libvirtd.service"
      "network-online.target"
      "zfs-mount.service"
      "zfs-volumes.target"
    ];
    unitConfig.ConditionPathExists = "/dev/zvol/Max/VMs/agent-host";
    path = [ pkgs.libvirt ];
    environment.LIBVIRT_DEFAULT_URI = "qemu:///system";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      virsh net-define ${network}
      if [[ "$(virsh net-info agent-host | awk '/^Active:/ {print $2}')" != yes ]]; then
        virsh net-start agent-host
      fi
      virsh define ${domain}
      if [[ "$(virsh domstate agent-host)" != running ]]; then
        virsh start agent-host
      fi
    '';
  };

  # CI builds this with the host, so a broken definition fails there.
  system.extraDependencies = [
    (pkgs.runCommand "agent-host-vm-valid"
      {
        nativeBuildInputs = [
          pkgs.libvirt
          pkgs.libxml2
        ];
      }
      ''
        virt-xml-validate ${domain} domain
        virt-xml-validate ${network} network
        touch $out
      ''
    )
  ];
}
