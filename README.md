# NixOS with Flake

NixOS and Home Manager configuration for several hosts and users. Needs Nix with flakes, and
Git (flakes only see tracked files).

## Update inputs

Every Saturday, CI (`.github/workflows/build.yml`, running `nix run .#ci`) updates `flake.lock`
and the packages in `pkgs/` (one that fails to update or build keeps its version, with a
warning). It builds every host and `user@host`, uploads what the upstream caches
(`lib/upstream-caches.nix`) lack to the binary cache (private Backblaze B2 bucket,
`nixos/core/binary-cache.nix`), and only then pushes the updates to `main`. Hosts download
those builds instead of compiling them:

```bash
git pull --ff-only          # just update
nh os switch                # just rebuild
```

A local `nix flake update` (`just update-local`) gives a lock CI has not built, so
everything not on the upstream caches is built locally. Run the workflow manually with
`gh workflow run build -f update-lock=true`, or run the same pipeline locally (e.g. during a
GitHub outage; usage in `ci/default.nix`):

```bash
nix run .#ci                     # check + build everything, upload nothing
nix run .#ci -- --push           # ... and upload to the cache
nix run .#ci -- --update-lock    # the weekly job: update lock and pkgs, build, upload, push
```

The cache holds only closure paths that are not on the upstream caches, are not sources, are at
least 64 KiB and are not repackaged vendor binaries (`vendorPackages` in `ci/default.nix`);
hosts build the small and vendor ones themselves. After each run on `main`, CI deletes builds
older than 7 days that `main` no longer uses, and vendor packages whatever their age.

Secrets, all in sops:

- `.github/secrets.yaml` (CI, and `nix run .#ci` locally; recipients `ci_github`, whose
  private half is the only GitHub secret `SOPS_AGE_KEY`, and the laptop key):
  `cache_signing_key`, `b2_key_id`/`b2_application_key` (read-write key for the bucket),
  `ai_rules_token` (fine-grained, Contents: read on the private `ai-rules` input).
- `users/ahmed/github.yaml` (every machine of ahmed's, including non-NixOS ones):
  `github_token` (fine-grained, read/write on ahmed's repositories), `git_name`, `git_email`
  (`nixConfig.git`: HTTPS credential helper for github.com, which also fetches private
  `git+https` inputs, and the commit identity).
- `nixos/core/binary-cache.yaml` (every host): `b2_key_id`/`b2_application_key`
  (read-only key), passed to the nix-daemon.
- `ci/public-terms.yaml` (laptop, the non-NixOS machine, CI): `terms`, one per line, that
  this public repository must never contain. `nix run .#public-terms` checks the working
  tree (`ci` runs it first); `.githooks/pre-push` checks what is pushed, commit messages
  included. Enable it once per clone: `git config core.hooksPath .githooks`.

A new host's system key (`host_<host>` in `.sops.yaml`) must be added to the
`nixos/core/binary-cache.yaml` rule, then `sops updatekeys nixos/core/binary-cache.yaml`.

## Customize

Every module in `nixos/` and `home/` is imported for every host and user, and does
nothing until it is enabled. Hosts and user profiles only switch features on:

```nix
# hosts/<host>/default.nix                # users/<user>[/<host>]/default.nix
nixConfig.hardware.bluetooth.enable = true;  nixConfig.cli.enable = true;
nixConfig.services.jellyfin = {
  enable = true;
  mediaDirs.movies = "/mnt/media/Movies";
};
```

Desktops are the exception: each has a NixOS half and a Home Manager half that only work
together, so a host lists them once in the registry (`hosts.<host>.desktops = [ "plasma" ];`,
schema in `lib/desktops.nix`), which turns on both halves for every user of that host. A user
or host opts out with `nixConfig.desktop.<name>.enable = false`.

Option path = file path: `nixos/hardware/bluetooth.nix` → `nixConfig.hardware.bluetooth`,
`home/desktop/plasma.nix` → `nixConfig.desktop.plasma`. `nixos/core/`,
`home/justfile.nix` and `home/checkout.nix` are always on; core takes host parameters such as
`nixConfig.core.boot.loader` (`systemd-boot` default, or `grub-bios` for firmware that
cannot boot Linux via UEFI). `nixConfig.checkout` is the path of this repo's clone, set
once per user (`users/<user>/default.nix`); nh and the justfile read it. Configs edited
at runtime (`nixConfig.writableConfigs`) are symlinks into the clone, mirroring `~/.config`, so
`git diff` shows every GUI or hand edit: `.host` entries under `users/<user>/<host>/config/`,
`.user` entries (the LazyVim config, plugins pinned by its `lazy-lock.json`) under
`users/<user>/config/`, shared by all of the user's machines.
A setting that is one upstream option
(`programs.steam.enable`) is set directly in the host, without a wrapper module.

## Layout

Details are in each file's header comment or `enable` description.

```text
flake.nix            inputs + outputs; the only place flake inputs are bound
registry.nix         users, hosts, user↔host assignment, per-host data
lib/                 builders (registry → configurations), shared data and functions
ci/                  `nix run .#ci`, the public-terms and lint checks
hosts/<host>/        NixOS entry point: feature flags, hardware, disko, host facts
nixos/               NixOS modules, all imported by nixos/default.nix
  core/              baseline of every host, always on
  desktop/ hardware/ services/
home/                Home Manager modules, all imported by home/default.nix
users/<user>/        Home Manager profile; users/<user>/<host>/ adds host-specific bits and app picks
overlays/            package fixes: default.nix is global, others are host-scoped via the registry
pkgs/<name>/         packages not in nixpkgs yet, written to its conventions (`nix build .#<name>`)
tests/               composition.nix (registry machinery, fixtures/), home-server.nix (VM test)
```

## Module composition

Only the builders in `lib/default.nix` read `registry.nix`; modules get its data as standard
options and `nixConfig.*`, and never import the registry or `lib/` builders.

Every registry host with `hosts/<host>/default.nix` becomes a NixOS system made of:

1. `sharedModules` from `flake.nix`: `nixos/` (all modules) and the third-party modules they use.
2. Registry data: `networking.hostName`, `nixConfig.users`,
   `nixConfig.primaryUser` (accounts are created by `nixos/core/users.nix`).
3. `hosts/<host>/default.nix`, which enables features and holds machine facts.

Each `user@host` Home Manager configuration is assembled from:

1. `sharedModules` from `flake.nix`: `home/` (all modules, plus the third-party
   modules they configure: plasma-manager, nix-flatpak).
2. Registry defaults (`home.username`, `home.homeDirectory`, `nixConfig.desktops`).
3. The user's profile `users/<user>/default.nix` (required).
4. The user's host profile `users/<user>/<host>/default.nix` (optional).
5. Extra modules listed in registry `hosts.<host>.userModules.<user>`.

Flake inputs reach only `flake.nix`, the two aggregators it binds (`home/default.nix`,
`nixos/core/flake-pinning.nix`) and profiles. The builder binds profiles lexically with
`lib.modules.importApply`, so a profile is a function returning a module:

```nix
{ inputs }:              # users/<user>/default.nix
{ config, ... }:
{
  imports = [ inputs.sops-nix.homeManagerModules.sops ];   # user-specific modules only
  nixConfig.cli.enable = true;
}
```

Host profiles receive `{ inputs, hostname }`; take `{ inputs, ... }` or `{ ... }`.
Shared `home/` modules hold features and setup; personal app picks live in host profiles.

Feature modules (`home/`, `nixos/`) use `config`, `lib`, and `pkgs`, not
`inputs` or the registry. Use `config.home.homeDirectory` for home paths in Home
Manager and `config.nixConfig.users.${config.nixConfig.primaryUser}` in NixOS. Shared
modules hold only host-agnostic settings; machine values (media directories, GPU
device paths, PRIME bus IDs) are set by the host, through the module's options or
upstream options (e.g. `hosts/asus-laptop/jellyfin.nix`). The builder supplies
registry values with `lib.mkDefault`, so a profile can override them normally; use
`lib.mkForce` for an intentional override of another explicit value.

Keep imports independent of `config` (enable flags gate `config`, never `imports`).
Do not move dependencies needed by imports into `_module.args`/`specialArgs`, which
leaks them into every module and can recurse. `importApply` preserves source locations
without assigning a path-only module key: differently bound instances must not
silently deduplicate.

## Adding a module, user or host

- Module: create `nixos/<dir>/<name>.nix` or `home/<dir>/<name>.nix` with
  `options.nixConfig.<dir>.<name>.enable = lib.mkEnableOption "…";` and
  `config = lib.mkIf config.nixConfig.<dir>.<name>.enable { … };`, then list it in the
  aggregator (`nixos/<dir>/default.nix` or `home/default.nix`).
- User: add it under `users` in `registry.nix` and create `users/<user>/default.nix`
  (`{ inputs }: { ... }: { ... }`) with a `home.stateVersion` and its feature flags.
- Host:
  1. Add it under `hosts` in `registry.nix` (platform, primary user,
     `userModules.<user>` assignment).
  2. For NixOS, create `hosts/<host>/default.nix` (hardware, disko, feature flags,
     `system.stateVersion`). Nothing to add in `flake.nix`: the host appears in
     `nixosConfigurations` automatically. For a desktop, list it in the registry's
     `hosts.<host>.desktops`.
  3. Optionally create `users/<user>/<host>/default.nix` for host-specific home
     configuration. Keep small assignment-specific additions in the registry list.

## Conventions

Every `.nix` file reads top to bottom in the same order. `nix fmt` owns whitespace; these
rules own the rest. They also apply to the private flakes built on this one.

1. **Header comment**: what the file is, in a line or two, plus any non-obvious why
   (an upstream bug, a constraint). A feature module whose `enable` description already
   says it needs a header only for the why. Usage details go next to the code they explain.
2. **Arguments**: `{ config, lib, pkgs, ... }:`, alphabetical. Profiles add the
   `importApply` layer first (`{ inputs }:`).
3. **`let`**: `cfg = config.nixConfig.<path>;` first, then values, then helper functions.
4. **`options.nixConfig.<path>`**: `enable` first, then the other options in the order the
   config uses them.
5. **`config`**: `lib.mkIf cfg.enable`; with sub-features,
   `lib.mkMerge [ base (lib.mkIf cfg.<sub>.enable { … }) … ]`, base first and
   sub-features in option order.

Inside a config block, attributes are grouped by concern (programs, services, files,
activation, secrets), one blank line between groups. A comment says *why*, never what the
next line already says; no commented-out code, no debug output. Repeated attribute sets
(sops secrets, systemd overrides) come from one local function or `lib.genAttrs`, so each
entry states only what differs. sops-nix defaults `key` to the attribute name; write `key`
only when it differs.

Lists keep their order: `home.packages`, `imports` and `systemPackages` order is part of
the derivation (and decides `buildEnv` conflicts). Add new entries next to related ones,
with a comment line per group.

A file that grows past one concern (e.g. widget settings inside a profile) moves that
concern into its own file beside it and imports it.

`checks.<system>.lint` (ci/lint.nix, run by `nix flake check` and CI) enforces the
mechanical part: statix anti-patterns and deadnix unused bindings. `deadnix -e` and
`statix fix` apply their fixes.

A pass that only applies these rules must leave every configuration's derivation unchanged
apart from this flake's own source path: compare `nix eval --raw …drvPath` (see
[Verification](#verification-without-activation)) before and after.

## Installing a new host (nixos-anywhere)

Remote install over SSH from this machine; it formats the disks in `hosts/<host>/disko.nix`.
Example: `home-server`.

1. Boot the target from the NixOS minimal ISO (`dd` it to a USB stick; verify with
   `sha256sum -c` and `cmp`). Set a root password (`sudo passwd root`), note its IP (`ip -4 a`).
2. Hardware config and disk ids, from the installer:
   ```bash
   ssh root@<ip> nixos-generate-config --no-filesystems --show-hardware-config > hosts/<host>/hardware-configuration.nix
   ssh root@<ip> ls -l /dev/disk/by-id/      # device for disko.nix
   ```
3. Registry entry, `hosts/<host>/{default,disko}.nix`, then `git add -A` (flakes only see tracked files)
   and `nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`.
4. Install (wipes the disk; reboots into the new system):
   ```bash
   nix run github:nix-community/nixos-anywhere -- --flake .#<host> root@<ip>
   ```
5. First login: `ssh root@<host>.local passwd <user>` (root accepts the primary user's keys
   via `nixConfig.services.openssh`).
6. Per-machine keys, generated on the host (private halves never leave it):
   - `age-keygen -o ~/.config/sops/age/keys.txt` (user secrets): add its public key to
     `.sops.yaml`, then `sops updatekeys <file>` here. The host's own recipient (system
     secrets) is `ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub`; nothing to generate.
   - Add the same user key to the `users/ahmed/github.yaml` rule, then
     `sops updatekeys users/ahmed/github.yaml`: its GitHub token fetches the private
     `ai-rules` input over HTTPS.
7. Commit and push here, then on the host the repo is a read-only clone (edits happen here):
   ```bash
   git clone https://github.com/alsaghir/nix-config.git ~/Projects/nix-config
   nix shell nixpkgs#nh -c nh os switch ~/Projects/nix-config     # first time; nh is installed by home-manager
   nix shell nixpkgs#nh -c nh home switch ~/Projects/nix-config
   ```
   The first switches fetch the private `ai-rules` input before the credential helper
   exists, so give git a temporary credential first, e.g.
   `nix shell nixpkgs#gh -c sh -c 'gh auth login && gh auth setup-git'` (undo with
   `gh auth logout` and `git config --global --unset-all credential.https://github.com.helper`).
   Afterwards: `git pull && nh os switch && nh home switch` (or `just` recipes).

## Verification without activation

New module files must be tracked by Git for `.#` flake targets to include them.
For an untracked local draft, use `path:.#` instead of `.#` in the commands below.
The formatter command checks formatting by applying it and fails if it changes files.

```bash
nix fmt -- --fail-on-change
nix build .#checks.x86_64-linux.composition --no-link
nix build .#checks.x86_64-linux.lint --no-link
nix eval --raw .#nixosConfigurations.asus-laptop.config.system.build.toplevel.drvPath
nix eval --raw '.#homeConfigurations."ahmed@asus-laptop".activationPackage.drvPath'
nix build --dry-run .#nixosConfigurations.asus-laptop.config.system.build.toplevel
nix build --dry-run '.#homeConfigurations."ahmed@asus-laptop".activationPackage'
```

The composition check (tests/composition.nix) builds the registry machinery against
`tests/fixtures/{users,hosts}`. None of these commands activates anything: review, then switch
the system and Home Manager separately.

### VM test

`checks.x86_64-linux.home-server` (tests/home-server.nix) boots home-server's real modules next
to a client VM and checks its services from the LAN. Sops secrets can't be decrypted there, so
KRdp is not covered. It needs KVM, takes a few minutes and is part of `nix flake check`.

```bash
nix build -L .#checks.x86_64-linux.home-server   # result/plasma.png: screenshot of the desktop
nix run .#checks.x86_64-linux.home-server.driverInteractive   # Python REPL: start_all(), home_server.shell_interact()
```
