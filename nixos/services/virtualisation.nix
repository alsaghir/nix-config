# Local virtualisation: socket-activated Docker (for dev containers and dockur Windows/macOS
# VMs) and libvirt/QEMU/KVM (for full desktop VMs and optional GPU passthrough).
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.nixConfig.services.virtualisation.enable =
    lib.mkEnableOption "Docker (on-demand) and libvirt/QEMU/KVM virtualisation";

  config = lib.mkIf config.nixConfig.services.virtualisation.enable {
    # Socket-activated: 0 RAM/CPU until a `docker` command runs.
    virtualisation.docker = {
      enable = true;
      enableOnDemand = true;
      autoPrune = {
        enable = true;
        dates = "weekly";
      };
    };

    # Full VMs (UEFI/OVMF is enabled by default in NixOS's libvirtd module).
    virtualisation.libvirtd = {
      enable = true;
      onBoot = "ignore";
      qemu = {
        package = pkgs.qemu_kvm;
        runAsRoot = true;
        swtpm.enable = true; # TPM 2.0 emulation (Windows 11, Secure Boot guests)
      };
    };
    virtualisation.spiceUSBRedirection.enable = true;

    # Installs virt-manager GUI, virt-install, virsh (via libvirt), and virt-viewer.
    programs.virt-manager.enable = true;

    environment.systemPackages = with pkgs; [
      docker-compose
      lazydocker
    ];
  };
}
