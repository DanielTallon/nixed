#✅ /.dotfiles/flake.nix ❌
{
  description = "NixOS Flake with Home Manager, Switchable Kernels";

  inputs = {
    # --- Community flakes ---
    nix-flatpak.url = "github:gmodena/nix-flatpak";
    areofyl-fetch.url = "github:areofyl/fetch";

    # --- Dendritic pattern machinery ---
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
    systems.url = "github:nix-systems/default-linux";

    # --- Discord-Nixcord
    nixcord.url = "github:4evy/nixcord";
    #nixpkgs-discord.url = "github:NixOS/nixpkgs/e158d9ed9b51c98974c5e66e1ba1c9e0255fecaa";
    ##✅nixcord.url = "github:4evy/nixcord?rev=91592e9f2abda5f8f06cb2834d533f1a385d45b7";
    ##✅nixcord.url = "github:4evy/nixcord?rev=998b3f6eac9cdbf1a496325af0ed8647d237ecb3";

    # --- Spotify-Spicetify (ad-free, themed Spotify) ---
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # --- Home Manager (follows unstable) ---
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # --- Kernel & extras ---
    chaotic.url = "github:chaotic-cx/nyx/nyxpkgs-unstable";

    # --- Multiverse (Pull Any Published Package) ---
    multiverse.url = "github:fzakaria/nixpkgs-multiverse";

    # --- Nix Index ---
    nix-index-database.url = "github:nix-community/nix-index-database";
      nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

    # --- Personal packages (Boot Gardener, LGL-Papercutter, Kenku-FM, Flow Desktop & wallpaperpicker) ---
    nix-packages.url = "github:DanielTallon/nix-packages";

    # --- Amethyst Mod Manager (native Linux mod manager, replacing Vortex) ---
    amethyst-mod-manager = {
      url = "github:ChrisDKN/Amethyst-Mod-Manager";
      # No nixpkgs follows: it needs Python 3.13, and with our nixpkgs that
      # means compiling qtwebengine. Its own pinned nixpkgs is cached.
    };

    #--- Proton-CachyOS ---
    nix-proton-cachyos = {
      url = "github:kimjongbing/nix-proton-cachyos";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # --- Luciole (Noctalia's file manager, trying it next to Dolphin) ---
    luciole = {
      url = "github:noctalia-dev/luciole";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # --- Plasma Manager ---
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # --- iets (faster Nix evaluation, desktop only) ---
    # No nixpkgs follows: that would change the build and miss numtide's cache.
    iets.url = "github:numtide/iets";

    # --- Stable (pinned packages, e.g. kenku-fm) ---
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-26.11";

    # --- Unstable (primary) ---
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  };

  # The only file in this repo that isn't a flake-parts module.
  # Every *.nix file under ./modules is auto-discovered
  # by import-tree — no manual imports list to keep in sync.
  outputs = inputs:
    let
    username = import ./username.nix;
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = import inputs.systems;
      imports = [
        inputs.flake-parts.flakeModules.modules
        inputs.home-manager.flakeModules.home-manager
        (inputs.import-tree ./modules)
      ];
      _module.args.username = username;
    };
}
      # NOTE:

