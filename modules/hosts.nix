# /.dotfiles/modules/hosts.nix
#NOTE:The only file that knows about concrete machines ("nixos", "nixos-stable").
# Those are the flake's configuration names; both machines' hostname is "nixos".
# Both hosts get the same system setup (`common`) and the same home-manager
# profile (`homeManager.desktop`). What differs:
#   - nixos:        nixos-unstable base, NVIDIA (newest driver), plus this
#                   desktop's own hardware bits (NTFS drive, CPU governor).
#   - nixos-stable: current stable release as the base, with `pkgs-unstable` as a per-package
#                   opt-in, NVIDIA production driver if present.
# Whether a machine has an NVIDIA card lives in hosts/<host>/gpu.nix, and its
# Windows boot entry (if any) in hosts/<host>/dualboot.nix. The bootstrap app
# (modules/bootstrap.nix) writes both by detecting the hardware. Timezone,
# language and keyboard overrides live in hosts/<host>/locale.nix (written
# by the nixed installer, modules/installer.nix; { } otherwise).
# Adding an aspect to both hosts = one more line in `common` below.
# Adding a new host = one more `mkHost` call plus a small host module.
{ inputs, config, lib, username, ... }:
let
  system = "x86_64-linux";

  # Desktop's base `pkgs` is nixos-unstable (see flake.nix); nixpkgs-stable
  # is the pinned secondary (kenku-fm, strawberry, obs-studio, bottles, vlc,
  # vulkan-loader/validation-layers). On nixos-stable it's the same set as
  # the base `pkgs`, so `pkgs-stable.foo` still resolves there.
  pkgs-stable = import inputs.nixpkgs-stable {
    inherit system;
    config.allowUnfree = true;
  };

  # nixos-unstable channel, exposed there as an opt-in secondary
  # (`pkgs-unstable.somePackage` in packages.nix).
  # nixos-unstable as a secondary package set, passed to both hosts. On
  # nixos-stable it's the opt-in (`pkgs-unstable.somePackage` in
  # packages.nix); on the desktop it's the same nixpkgs as the base `pkgs`.
  pkgs-unstable = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };

  # Everything both hosts share outside their own host module: the
  # home-manager wiring and the specialArgs. `nixpkgs` picks the base channel.
  #
  # Both hosts use the hostname "nixos", so the hostname can't tell nh (or
  # the bootstrap app) which nixosConfigurations entry this machine is.
  # `name` is that entry; it's written to /etc/nixed-host and NH_OS_FLAKE
  # points nh at it, so a plain `nh os switch` builds the right one.
  #
  # firstBoot = true makes the `<name>-firstboot` entry the installer builds:
  # the same machine minus the few packages no binary cache has (they're
  # wrapped in `lib.optionals (!config.custom.firstBoot)` where they're
  # listed). A fresh install is then almost all downloads. /etc/nixed-host
  # and NH_OS_FLAKE still say `name`, so the first normal `nh os switch`
  # builds the full config and adds those packages.
  mkHost = { name, nixpkgs, hostModule, extraArgs ? { }, firstBoot ? false }:
    let args = { inherit inputs pkgs-stable pkgs-unstable username; } // extraArgs;
    in nixpkgs.lib.nixosSystem {
      specialArgs = args;
      modules = [
        { nixpkgs.hostPlatform = system; }
        {
          options.custom.firstBoot = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Leave out packages that would compile from source (the installer's first build).";
          };
          config.custom.firstBoot = firstBoot;
        }
        {
          networking.hostName = "nixos";
          environment.etc."nixed-host".text = name;
          environment.sessionVariables.NH_OS_FLAKE = "/home/${username}/.dotfiles#${name}";

          # Tie each generation to the config that built it, so a rollback
          # can be traced back to its source without GitHub.
          # `nixos-rebuild list-generations` / `nixos-version
          # --configuration-revision` show the commit ("-dirty" if built
          # with uncommitted changes), and /etc/nixos-config-source is a
          # read-only copy of the flake's git-tracked files as built.
          system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or "unknown";
          environment.etc."nixos-config-source".source = inputs.self;
        }
        inputs.home-manager.nixosModules.home-manager
        hostModule
        {
          home-manager = {
            backupFileExtension = "backup";
            useGlobalPkgs = true;
            useUserPackages = true;
            sharedModules = [ inputs.plasma-manager.homeModules.plasma-manager ];
            extraSpecialArgs = args;
            users.${username}.imports = [ config.flake.modules.homeManager.desktop ];
          };
        }
      ];
    };

  # Every feature both hosts get, one line each. A feature is a file under
  # modules/ that defines flake.modules.nixos.<name>,
  # flake.modules.homeManager.<name>, or both; listing the name here pulls in
  # whichever halves exist (the home-manager half via homeManager.desktop
  # below). Dropping a feature = deleting its line.
  features = [
    # --- System ---
    "audio"
    "bluetooth"
    "bootloader"
    "chaotic"
    "hardening"
    "hardware"
    "kernel"
    "locale"
    "multiverse"
    "networking"
    "nix"
    "nvidia"
    "tailscale"
    "user"
    "vm"
    "zram"

    # --- Desktop ---
    "display"
    "flatpak"
    "ghostty"
    "icons"
    "kate"
    "konsole"
    "krohnkite"
    "plasma"
    "wallpaper"
    "wallpaperPicker"
    "xdgUserDirs"

    # --- Shell ---
    "aliases"
    "fastfetch"
    "fetch"
    "fish"
    "superfile"

    # --- Dev ---
    "git"

    # --- Apps ---
    "brave"
    "discord"
    "glava"
    "iphone"
    "librewolf"
#     "luciole"
    "packages"
    "spotify"
    "tauon"
    "vlc"

    # --- Gaming ---
    "gaming"
    "ludusavi"
    "steam"
  ];

  # The `class` half (nixos or homeManager) of every feature that has one.
  # A name with neither half is a typo, so it fails instead of doing nothing.
  featureModules = class:
    let
      inherit (config.flake) modules;
      unknown = lib.filter (name: !(modules.nixos ? ${name} || modules.homeManager ? ${name})) features;
    in
    lib.throwIf (unknown != [ ]) "modules/hosts.nix: no feature named ${lib.concatStringsSep ", " unknown}"
      (map (name: modules.${class}.${name}) (lib.filter (name: modules.${class} ? ${name}) features));
in
{
  #---Shared system setup: every feature's NixOS half, for both hosts---
  flake.modules.nixos.common = {
    imports = featureModules "nixos" ++ [
      {
        # Boot Gardener pins. Shared file: a pin points at store paths that
        # only exist on the machine that made it, so clear pins before
        # building the other host (see Boot Gardener's --output flag for
        # per-host files if that gets annoying).
        custom.limineManualPins = builtins.fromJSON (builtins.readFile ../limine-pins.json);
      }
    ];
  };

  #--- Rolling release, NVIDIA ---
  flake.modules.nixos.desktop = {
    imports = [
#       inputs.determinate.nixosModules.default
      config.flake.modules.nixos.common
      ../hosts/desktop/hardware-configuration.nix
      ../hosts/desktop/gpu.nix # hasNvidia, written by the bootstrap app
      ../hosts/desktop/dualboot.nix # Windows entry, written by the bootstrap app
      ../hosts/desktop/locale.nix # timezone/language/keyboard, from the nixed installer
      config.flake.modules.nixos.niri # Niri + Noctalia, the default session; Plasma stays a choice at login (modules/desktop/niri.nix)
      config.flake.modules.nixos.cyber-sounds # Cyberpunk key clicks and window sounds in Niri (modules/desktop/cyber-sounds.nix)
      inputs.iets.nixosModules.default # iets, a faster Nix evaluator; its cache is set below
      { iets.classic.enable = true; } # Puts iets in front of `nix`; IETS_NIX_FALLBACK=always forces the real Nix

      {
        system.stateVersion = "25.11";
        programs.gamemode.settings.cpu.pin_cores = "0-15"; # 14700KF P-core threads
        custom.vm.gpuPassthrough.enable = true;

        # numtide's binary cache, for prebuilt iets (faster Nix evaluation).
        # It ranks itself above cache.nixos.org (30 vs 40, lower wins), so
        # priority=50 keeps it as a fallback for what the others don't have.
        nix.settings = {
          substituters = [ "https://cache.numtide.com?priority=50" ];
          trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
          # Nix's defaults run 28 builds at once, each using every thread. A
          # big update then ran out of RAM (31 GB) and apps got killed. 2 x 8
          # kept 9 GB free during the same update.
          max-jobs = 2; # builds at once
          cores = 8; # threads per build
        };

        # This machine's mounts (btrfs options, /home and /nix subvolumes,
        # the NTFS drive) live in hosts/desktop/hardware-configuration.nix.
        # nixed publishes that file as a blank placeholder, so a fresh
        # install of this host only sees the disks it actually has. Setting
        # them here gave a fresh install a /home with no fsType.
      }
    ];
  };

  #--- Versioned release, NVIDIA auto-detected ---
  flake.modules.nixos.nixosStable = {
    imports = [
      config.flake.modules.nixos.common
      ../hosts/nixos-stable/hardware-configuration.nix
      ../hosts/nixos-stable/gpu.nix # hasNvidia, written by the bootstrap app
      ../hosts/nixos-stable/dualboot.nix # Windows entry, written by the bootstrap app
      ../hosts/nixos-stable/locale.nix # timezone/language/keyboard, from the nixed installer
      config.flake.modules.nixos.niri # Niri + Noctalia, the default session; Plasma stays a choice at login (modules/desktop/niri.nix)

      ({ config, lib, ... }: {
        # Not the release this host runs (that's nixpkgs-stable in flake.nix).
        # It only keeps old data formats working, so leave it on upgrades.
        system.stateVersion = "26.05";

        # Stable machines get NVIDIA's conservative production driver branch
        # instead of the desktop's `latest`. Only takes effect when
        # hasNvidia = true. mkForce because nvidia.nix sets the package
        # with a plain assignment.
        hardware.nvidia.package = lib.mkForce config.boot.kernelPackages.nvidiaPackages.production;

        # --- Building from source without running out of memory ---
        # The patched niri (modules/desktop/niri.nix) is in no binary cache,
        # so this machine compiles it. Nix's defaults run one build per CPU
        # thread, each using every thread, and a big Rust build next to
        # others filled RAM until oomd killed the terminal running the
        # rebuild. Fewer builds at once, and the daemon is throttled (made to
        # swap to zram) at 75% of RAM instead of starving the desktop.
        nix.settings.max-jobs = 2;
        nix.settings.cores = 4;
        systemd.services.nix-daemon.serviceConfig.MemoryHigh = "75%";
        # More zram than the shared 25% (modules/system/zram.nix) for compiles.
        zramSwap.memoryPercent = lib.mkForce 50;

        # Kernel: same as the desktop. The main entry uses kernel.nix's
        # default kernelProvider, with the LTS specialisation as a fallback.
      })
    ];
  };

#---Per-user setup: every feature's home-manager half. Configures your home
# directory and user-session state, not the whole OS. Shared by both hosts.
  flake.modules.homeManager.desktop = {
    imports = featureModules "homeManager";
  };

  flake.nixosConfigurations = lib.concatMapAttrs
    (name: host: {
      ${name} = mkHost (host // { inherit name; });
      # What the installer builds first (see firstBoot above mkHost).
      "${name}-firstboot" = mkHost (host // { inherit name; firstBoot = true; });
    })
    {
      nixos = {
        nixpkgs = inputs.nixpkgs;
        hostModule = config.flake.modules.nixos.desktop;
      };
      nixos-stable = {
        nixpkgs = inputs.nixpkgs-stable;
        hostModule = config.flake.modules.nixos.nixosStable;
      };
    };
}
