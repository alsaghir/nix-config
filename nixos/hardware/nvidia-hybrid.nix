{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Workaround: without these hooks the machine re-suspends right after resume.
  # Drop once fixed upstream: https://gitlab.gnome.org/GNOME/gnome-settings-daemon/-/issues/903#note_2619256
  nvidiaSuspendCondition = {
    ConditionPathExists = "/proc/driver/nvidia/suspend";
  };

  nvidiaSuspendCmd =
    action: "${pkgs.bash}/bin/bash -c 'echo \"${action}\" > /proc/driver/nvidia/suspend'";

  nvidiaSuspendServices = {
    systemd.services = {
      nvidia-suspend = {
        unitConfig = nvidiaSuspendCondition;
        serviceConfig.ExecStart = [
          ""
          (nvidiaSuspendCmd "suspend")
        ];
      };

      # Override for nvidia-resume.service
      nvidia-resume = {
        unitConfig = nvidiaSuspendCondition;
        serviceConfig.ExecStart = [
          ""
          (nvidiaSuspendCmd "resume")
        ];
      };

      # Required even if hibernate is not used
      nvidia-suspend-then-hibernate = {
        unitConfig = nvidiaSuspendCondition;
        serviceConfig.ExecStart = [
          ""
          (nvidiaSuspendCmd "suspend")
        ];
      };
    };
  };
in
{
  options.nixConfig.hardware.nvidia-hybrid.enable =
    lib.mkEnableOption "NVIDIA PRIME offload (hybrid iGPU + dGPU); the host sets hardware.nvidia.prime.*BusId";

  # mkMerge, not `//`: `//` is shallow, so the second `systemd` attrset would replace the first.
  config = lib.mkIf config.nixConfig.hardware.nvidia-hybrid.enable (
    lib.mkMerge [
      {
        services.xserver.videoDrivers = [ "nvidia" ];

        boot.extraModprobeConfig = ''
          options nvidia NVreg_EnableS0ixPowerManagement=1
        '';

        # Modern graphics option
        hardware.graphics.enable = true;
        hardware.graphics.enable32Bit = true; # 32‑bit GL/Vulkan for Steam/Wine
        hardware.graphics.extraPackages = with pkgs; [
          # For NVIDIA/VAAPI support (required for HWA in browsers)
          nvidia-vaapi-driver
        ];

        hardware.nvidia = {
          package = config.boot.kernelPackages.nvidiaPackages.production;
          modesetting.enable = true;
          open = true;
          powerManagement.enable = true;
          # Runtime D3 power-off of the dGPU when idle (PRIME offload only).
          # nvidia-persistenced keeps the GPU awake, so it must stay off.
          powerManagement.finegrained = true;
          nvidiaPersistenced = false;
          nvidiaSettings = true;
          prime = {
            offload.enable = true;
            offload.enableOffloadCmd = true;
            sync.enable = false;
          };
        };

        # Exposes switcherooctl so Plasma's launcher/Dolphin offers "Launch using Dedicated Graphics Card".
        services.switcherooControl.enable = true;

        environment.shellAliases = {
          gpustat = "nvidia-smi";
          offload-gl = "nvidia-offload glxinfo -B | grep -E 'OpenGL (vendor|renderer)'";
        };
      }
      nvidiaSuspendServices
    ]
  );
}
