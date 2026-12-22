# NixOS entry point for asus-laptop (built because registry.nix lists it and this file exists).
# Every module of nixos/ is already imported (flake.nix); this file switches features on and
# holds laptop-only facts.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix
    ./jellyfin.nix
  ];

  nixConfig = {
    hardware = {
      asus = {
        enable = true;
        chargeLimit = 60;
      };
      bluetooth.enable = true;
      nvidia-hybrid.enable = true;
    };
    services = {
      nix-ld.enable = true;
      virtualisation.enable = true;
    };
  };

  # PRIME bus IDs: `lspci | grep -E "VGA|3D"`, format PCI:<bus>:<device>:<function>
  hardware.nvidia.prime = {
    amdgpuBusId = "PCI:6:0:0";
    nvidiaBusId = "PCI:1:0:0";
  };

  programs.steam.enable = true;
  # Scrolling column tiling KWin plugin + widgets (toggle in System Settings → KWin Scripts)
  programs.konveyor.enable = true;
  services.printing.enable = true;
  # VPN daemon + warp-cli; GUI: "Cloudflare WARP" launcher (warp-taskbar tray icon)
  services.cloudflare-warp.enable = true;

  # System sops identity: no SSH host key here (openssh is off), so system secrets use the
  # primary user's age key (ahmed_asus_laptop in .sops.yaml); root reads it at activation.
  sops = {
    age.keyFile = "${
      config.users.users.${config.nixConfig.primaryUser}.home
    }/.config/sops/age/keys.txt";
    # Same encrypted extra root CA as users/ahmed/asus-laptop/default.nix, so root's nix-daemon
    # can also fetch over TLS-intercepting networks during `nh os switch`.
    secrets.extra_ca_cert = {
      sopsFile = ../../users/ahmed/asus-laptop/extra-ca.yaml;
      key = "ca_cert";
    };
  };
  # Secrets are set up during initrd activation, before /home would otherwise be mounted;
  # without this the key is missing at boot and the nix-daemon gets no B2 credentials.
  fileSystems."/home".neededForBoot = true;

  systemd.services.nix-daemon-ca-bundle = {
    description = "Build CA bundle with extra root CA for nix-daemon";
    before = [ "nix-daemon.service" ];
    wantedBy = [ "nix-daemon.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      tmp=$(mktemp /run/nix-daemon-ca-bundle.XXXXXX)
      cat ${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt > "$tmp"
      ca=${lib.escapeShellArg config.sops.secrets.extra_ca_cert.path}
      if [ -s "$ca" ]; then
        printf '\n' >> "$tmp"
        cat "$ca" >> "$tmp"
      fi
      chmod 0644 "$tmp"
      mv -f "$tmp" /run/nix-daemon-ca-bundle.crt
    '';
  };
  systemd.services.nix-daemon.environment.NIX_SSL_CERT_FILE = "/run/nix-daemon-ca-bundle.crt";

  # Laptop-only kernel choice (keep servers/VMs on default kernel)
  boot.kernelPackages = pkgs.linuxPackages_zen;

  # Peripherals used with this machine
  hardware.opentabletdriver.enable = true;
  programs.droidcam.enable = true;

  # Cap all Nix builds (system and home-manager, both go through the daemon) at half the CPU.
  # Percent is per thread: this laptop has 16 (`nproc`), so 800% = 8 threads.
  systemd.services.nix-daemon.serviceConfig.CPUQuota = "800%";

  # Laptop memory tuning: fast compressed RAM swap; keep a small swapfile fallback
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 150;
    priority = 100;
  };
  swapDevices = [
    {
      device = "/swap/swapfiles/swapfile";
      priority = 50;
      size = 32 * 1024;
    }
  ];

  system.stateVersion = "25.05";
}
