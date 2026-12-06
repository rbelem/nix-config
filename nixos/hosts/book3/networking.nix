{ config, pkgs, ... }: {
  networking.hostName = "book3"; # Define your hostname.

  # Enables wireless support via wpa_supplicant.
  # networking.wireless.enable = true;

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  environment.systemPackages = with pkgs; [wireguard-tools proton-vpn];

  networking.wireless.iwd.enable = true;

  # Enable networking
  networking.networkmanager.enable = true;
  networking.networkmanager.wifi.backend = "iwd";

  # Tailscale
  services.tailscale = {
    enable = true;
    openFirewall = true;
    # Subnet router: laptop advertises the local network so the phone can access it
    # https://wiki.nixos.org/wiki/Tailscale
    useRoutingFeatures = "both";      # subnet router + accept routes when roaming
    extraUpFlags = [
      "--advertise-routes=192.168.50.0/24"
      "--accept-dns"
      "--operator=rodrigo"       # CLI without sudo
    ];
  };
  # Force tailscaled to use nftables (avoids iptables conflicts)
  # https://wiki.nixos.org/wiki/Tailscale#Native_nftables_Support_(Modern_Setup)
  systemd.services.tailscaled.serviceConfig.Environment = [
    "TS_DEBUG_FIREWALL_MODE=nftables"
  ];

  # SSH daemon — remote access via tailscale (tailscale0 is trusted) or local network
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings.PasswordAuthentication = true;
    settings.KbdInteractiveAuthentication = true;

    # Post-quantum host key only: hybrid ML-DSA-44 + Ed25519. OpenSSH has no
    # pure-PQ signature key yet, and its client preference ranks ssh-ed25519
    # above ssh-mldsa44-ed25519 — so keeping a classical host key means peers
    # silently negotiate a non-PQ signature. This drops them.
    # Trade-off: clients older than OpenSSH 10.x cannot connect.
    hostKeys = [
      {
        type = "mldsa44-ed25519";
        path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
      }
    ];
  };

  # Firewall (nftables)
  # https://wiki.nixos.org/wiki/Tailscale#Native_nftables_Support_(Modern_Setup)
  networking.nftables.enable = true;
  networking.firewall = {
    enable = true;
    trustedInterfaces = [ "tailscale0" ];
    allowedTCPPorts = [ 4096 49374 9119 ]; # opencode serve + opencode service + hermes dashboard
    allowedUDPPorts = [ 41641 ];
    # Subnet router — WireGuard traffic may have source IP
    # different from the incoming interface
    checkReversePath = "loose";
    # Deskflow (KVM server) — accept client connections from the LAN only
    # (default port 24800/tcp; nftables syntax, see networking.nftables.enable)
    extraInputRules = ''
      ip saddr 192.168.50.0/24 tcp dport 24800 accept comment "deskflow"
    '';
  };
  # Faster boot (Tailscale doesn't need to wait for network online)
  systemd.network.wait-online.enable = false;
  boot.initrd.systemd.network.wait-online.enable = false;

  # Restart NetworkManager after suspend
  systemd.services.nmcli-radio-on = {
    enable = true;
    wantedBy = [ "suspend.target" ];
    after = [ "systemd-suspend.service" ];
    script =
      ''
        ${pkgs.networkmanager}/bin/nmcli radio wifi off
        sleep 3
        ${pkgs.networkmanager}/bin/nmcli radio wifi on
      '';
    serviceConfig.Type = "oneshot";
  };
}
