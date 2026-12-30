# Every NixOS host: NetworkManager, DNS (resolved, DNSSEC), mDNS (avahi).
{
  lib,
  ...
}:
{
  networking.networkmanager.enable = true;
  services.resolved = {
    enable = true;
    settings.Resolve = {
      DNSOverTLS = "false";
      # allow-downgrade validates DNSSEC when supported without breaking corporate internal DNS.
      DNSSEC = "allow-downgrade";
      # Used only when DHCP provides no nameservers (corporate Wi-Fi blocks outbound 8.8.8.8).
      FallbackDNS = [
        "8.8.8.8"
        "8.8.4.4"
      ];
    };
  };
  # DHCP on every interface (nixos-generate-config's default).
  networking.useDHCP = lib.mkDefault true;
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    settings = {
      publish = {
        disable-publishing = false;
        publish-addresses = true;
      };
    };
  };
  networking.dhcpcd.extraConfig = "nohook resolv.conf";

  # Pin Netlify-hosted docs/Nix sites to Netlify's reachable load-balancer IP.
  networking.extraHosts = ''
    75.2.60.5 docs.kargo.io
    75.2.60.5 flake.parts
    75.2.60.5 flakehub.com
    75.2.60.5 kops.sigs.k8s.io
    75.2.60.5 nix.dev
    75.2.60.5 protondb.com
    75.2.60.5 search.nixos.org
    75.2.60.5 status.nixos.org
    75.2.60.5 tokio.rs
    75.2.60.5 www.protondb.com
    75.2.60.5 www.tokio.rs
  '';
}
