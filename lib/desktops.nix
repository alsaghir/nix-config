# nixConfig.desktops: the desktops a host runs, declared once in the registry
# (registry.nix → hosts.<host>.desktops) and injected into both NixOS and Home Manager by
# lib/default.nix, because each desktop has a system half and a per-user half that only work
# together. Each listed desktop's modules (nixos/desktop/<name>.nix, home/desktop/<name>.nix)
# default their `enable` to on; set `nixConfig.desktop.<name>.enable = false` in a host or user
# profile to opt out. Pure option declaration, valid in either module system.
{ lib, ... }:
{
  options.nixConfig.desktops = lib.mkOption {
    type = lib.types.listOf (
      lib.types.enum [
        "gnome"
        "niri"
      ]
    );
    default = [ ];
    description = "Desktops this host runs; enables their NixOS and Home Manager modules.";
  };
}
