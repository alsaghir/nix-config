# Every Home Manager module of this repo, wired once in flake.nix for every user@host.
# justfile.nix is always on; everything else is off until a user profile enables it with
# `nixConfig.<dir>.<file>.enable = true` (option path = file path under home/).
#
# Third-party modules are imported here too, so feature modules can set their options; each
# of them does nothing until its own enable option is set.
{ inputs }:
{
  imports = [
    inputs.plasma-manager.homeModules.plasma-manager
    inputs.nix-flatpak.homeManagerModules.nix-flatpak

    ./justfile.nix
    ./checkout.nix
    ./ai.nix
    ./azure.nix
    ./certs.nix
    (inputs.nixpkgs.lib.modules.importApply ./cli.nix {
      nixIndexPackages = inputs.nix-index-database.packages;
    })
    ./dev.nix
    ./flatpak.nix
    ./git.nix
    ./lan-cache.nix
    ./lazyvim.nix
    ./rust.nix
    ./ssh.nix
    ./ssh-keys.nix
    ./desktop/common.nix
    ./desktop/plasma.nix
  ];
}
