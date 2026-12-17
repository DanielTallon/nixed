# /.dotfiles/modules/gaming/steam.nix
# Steam, its Proton compat tools, and the Steam-only helper tools.
# Per-game Wine DPI overrides are the home-manager half at the bottom of this
# file (custom.protonDpi).
#
# ===================== Vortex (manual setup) =====================
# Vortex isn't declared here on purpose. It's a Windows installer inside a
# Proton prefix and updates itself, and its Steam shortcut and launch options
# live in shortcuts.vdf / localconfig.vdf, which Steam rewrites. Nix would
# only fight both of them. These are the steps to set it up again:
#
#  1. Download the Vortex installer from Nexus Mods. In Steam: Add a Game >
#     Add a Non-Steam Game > pick the installer. Properties > Compatibility >
#     force Proton 11.0. Run it and install to the default location.
#  2. Point the shortcut's target at the installed Vortex.exe
#     (Program Files/Black Tree Gaming Ltd/Vortex) and rename it "Vortex".
#     Its prefix is steamapps/compatdata/<shortcut appid>/ (currently 3133531074).
#  3. Add games in Vortex by their Z:\ path. Staging folder:
#     ~/Games/Vortex/{game}. Deployment method: Symlink (the only one it offers).
#     Proton 11 stores those symlinks as Windows reparse points, which
#     Proton-Wineland reads fine in the game's own prefix.
#  4. Witcher 3 (Steam 292030) keeps running on Proton-Wineland.
#     In the Vortex prefix, make "Documents/The Witcher 3" a symlink to the
#     game prefix's copy (compatdata/292030/pfx/drive_c/users/steamuser/Documents/The Witcher 3).
#     Don't use MO2-LINT for it: its wrapper pins Wineland's /nix/store path.
#  5. Cyberpunk 2077 (in ~/Games) launch option, for CET/RED4ext:
#       WINEDLLOVERRIDES="winmm,version=n,b" %command%
#
#  Updates: let Vortex update itself. If its installer fails under Proton,
#  run the new installer in the same prefix:
#    protontricks-launch --appid 3133531074 <installer.exe>
#  After any Vortex, Proton, Wineland or game update (or a Steam file
#  verify), open Vortex and click Deploy. If mods stop loading, Purge, then
#  Deploy. Before a big Vortex version jump, back up the compatdata folder.
# =================================================================
{
  flake.modules.nixos.steam = { config, lib, pkgs, ... }:
  let
    noctalia = config.programs.noctalia.package;
    # See "Night light off while a game runs" below.
    gameNightLight = config.programs.noctalia.enable
      && lib.versionOlder "5.6.0" noctalia.version;

    # --- `cursor capture` skip list ---
    # Steam appids that `cursor capture` leaves alone (see "Cursor lock" below).
    # A game listed here also has the lock taken back out on the next run.
    # The appid is in the game's store URL, or Properties > Updates.
    # Steam's own Proton/runtime entries are skipped without being listed.
    cursorCaptureSkip = {
      "993090" = "Lossless Scaling, a tool, not a game";
      "1495710" = "Cyberpunk 2077 Bonus Content, nothing to launch";
      "292030" = "The Witcher 3, freezes under gamescope";
    };
    cursor = pkgs.writers.writePython3Bin "cursor" {
      libraries = [ pkgs.python3Packages.vdf ];
      flakeIgnore = [ "E501" ];
    } (builtins.replaceStrings
      [ "SKIP: dict[str, str] = {}  # @skip-list@" ]
      [ ("SKIP: dict[str, str] = {\n"
        + lib.concatStrings (lib.mapAttrsToList
            (appid: why: "    ${builtins.toJSON appid}: ${builtins.toJSON why},\n")
            cursorCaptureSkip)
        + "}") ]
      (builtins.readFile ./cursor-capture.py));
  in
  {
    # --- Gameing: Steam ---
    programs.steam = {
      enable = true;
      # GameMode for the whole Steam session, so no per-game launch option is needed.
      # Registers the launcher's own PID with gamemoded right before it execs into
      # bubblewrap, so that PID becomes Steam's sandbox and stays registered until
      # Steam fully quits. Renice and core pinning are set before Steam starts, so
      # Steam and every game it launches inherit them.
      # (Preloading libgamemodeauto into Steam instead breaks steamwebhelper:
      # Steam won't start, "unexpected error during startup (0x3009)".)
      package = pkgs.steam.override {
        extraPreBwrapCmds = ''
          ${pkgs.gamemode}/bin/gamemoded -r$$ >/dev/null \
            || echo "steam: couldn't start GameMode, launching without it" >&2
        '';
      };
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = true;
      # Steam: faster game installs from another PC on your network
      localNetworkGameTransfers.openFirewall = true;
      protontricks.enable = true;
      # Steam Input on Wayland: turns Steam's X11 input events into uinput
      # events, so controller-to-keyboard/mouse mappings reach games under niri.
      extest.enable = true;
      extraCompatPackages = with pkgs; [
        proton-ge-bin
#         inputs.nix-packages.packages.${pkgs.stdenv.hostPlatform.system}.proton-ge-w3rt
        # Proton-Wineland, AVX2 build. nixpkgs calls it "Proton-Wineland-v3";
        # renamed to "Proton-Wineland", the name Steam already has saved for
        # Witcher 3, so the game keeps it. nixpkgs keeps the name the same
        # across updates, so the choice also survives every version bump.
        (proton-wineland-v3-bin.overrideAttrs { steamDisplayName = "Proton-Wineland"; })
        #inputs.nix-proton-cachyos.packages.${pkgs.stdenv.hostPlatform.system}.proton-cachyos
        #run: nix flake update nix-proton-cachyos, first before uncommenting out the line above.
      ];
    };

    # --- Steam helper tools ---
    # steamtinkerlaunch brings its own xdotool, xwininfo and yad.
    environment.systemPackages = with pkgs; [
      steamtinkerlaunch
      # Cursor lock: `cursor capture` (Steam fully closed) adds
      #   gamescope -W <w> -H <h> -r <hz> -f --force-grab-cursor --
      # to every installed game's launch options, so the cursor can't slide
      # onto the other monitor and throw off the game's resolution. Size and
      # refresh rate come from the largest monitor in niri (or --size
      # 3440x1440@144). Existing options are kept: env vars stay in front,
      # wrappers like gamemoderun and RoN's bash -c run inside gamescope.
      # Games that already use gamescope aren't touched. Run it again after
      # installing games. `cursor release` takes it all back out, and both
      # take -n (dry run). Skip list: cursorCaptureSkip above.
      # gamescope needs programs.gamescope.capSysNice = false (gaming.nix).
      cursor
      # DLSS override (from CachyOS-Settings). Steam launch option:
      #   dlss-swapper %command%
      # Proton downloads NVIDIA's newest DLSS files for the game, and DXVK-NVAPI
      # forces the newest preset for upscaling (SR), ray reconstruction (RR) and
      # frame generation (FG). Needs a Proton with recent DXVK-NVAPI (GE does).
      (writeShellApplication {
        name = "dlss-swapper";
        text = ''
          export PROTON_ENABLE_NGX_UPDATER=1
          export DXVK_NVAPI_DRS_NGX_DLSS_RR_OVERRIDE=on
          export DXVK_NVAPI_DRS_NGX_DLSS_SR_OVERRIDE=on
          export DXVK_NVAPI_DRS_NGX_DLSS_FG_OVERRIDE=on
          export DXVK_NVAPI_DRS_NGX_DLSS_RR_OVERRIDE_RENDER_PRESET_SELECTION=render_preset_latest
          export DXVK_NVAPI_DRS_NGX_DLSS_SR_OVERRIDE_RENDER_PRESET_SELECTION=render_preset_latest
          exec "$@"
        '';
      })
    ];

    # systemd-oomd: Steam runs each game in its own app-steam-app<id>-<pid>.scope.
    # Mark those kill-last, so oomd picks a background app before the game.
    # The "app-steam-" prefix drop-in covers every game. See modules/system/zram.nix.
    systemd.user.units."app-steam-.scope" = {
      overrideStrategy = "asDropin";
      text = ''
        [Scope]
        ManagedOOMPreference=avoid
      '' + lib.optionalString gameNightLight ''

        # Daytime screen color while any game runs (game-night-light below).
        [Unit]
        Wants=game-night-light.service
      '';
    };

    # --- Night light off while a game runs ---
    # Every game scope above pulls this in. It shows Noctalia's daytime color
    # (no warm tint) for as long as at least one game is open, and the last
    # game to close lets it stop (StopWhenUnneeded), which hands the color
    # back to night light. It never turns night light on or off: when night
    # light is off it does nothing, and Mod+N during a game works as usual.
    # Noctalia keeps this only in memory, so restarting Noctalia clears it.
    # Vortex runs as a non-Steam shortcut in a scope too, so it counts as a game.
    #
    # Needs Noctalia's nightlight-temperature-set, added after 5.6.0 (Nov
    # 2026). Until nixpkgs ships a newer Noctalia this is left out of the
    # build, and it turns itself on with the update that brings one.
    systemd.user.services.game-night-light = lib.mkIf gameNightLight {
      description = "Daytime screen color while a Steam game runs";
      # Only under Niri, where Noctalia runs; in Plasma it's skipped quietly.
      requisite = [ "noctalia.service" ];
      after = [ "noctalia.service" ];
      unitConfig.StopWhenUnneeded = true;
      path = [ noctalia ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      # The day temperature from Noctalia's own settings, so this follows it.
      script = ''
        day=$(noctalia msg config-get nightlight.temperature_day)
        noctalia msg nightlight-temperature-set "$day"
      '';
      preStop = ''
        noctalia msg nightlight-temperature-clear
      '';
    };

    # --- Steam Shaders Set To Use Multicore Setup ---
    systemd.user.services.steam-shader-config = {
      description = "Configure Steam shader preprocessing threads";
      wantedBy = [ "default.target" ];
      path = with pkgs; [ coreutils gnugrep ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        THREADS=$(nproc)
        # Reserve 4 threads for the system, minimum 4 for Steam
        STEAM_THREADS=$((THREADS - 4))
        if [ $STEAM_THREADS -lt 4 ]; then
          STEAM_THREADS=4
        fi

        # Steam's real data dir. ~/.steam/steam is a symlink to it that Steam
        # makes on its first run, so only write here and never create
        # ~/.steam/steam ourselves: if it already exists as a plain folder,
        # Steam can't make its link and stops with "Couldn't set up Steam
        # data". (An older version of this service did exactly that.)
        # On my system: 24 shader threads that ends once the shaders are processed
        steam_root="$HOME/.local/share/Steam"
        mkdir -p "$steam_root"
        echo "unShaderBackgroundProcessingThreads $STEAM_THREADS" > "$steam_root/steam_dev.cfg"

        # Repair: ~/.steam/steam is a plain folder. Move its contents into
        # the real data dir (keeping what's already there), replace it with
        # the link Steam expects, and drop ~/.steam/bin so Steam rebuilds it.
        if [ -d "$HOME/.steam/steam" ] && [ ! -L "$HOME/.steam/steam" ]; then
          cp -a --update=none "$HOME/.steam/steam/." "$steam_root/"
          rm -rf "$HOME/.steam/steam" "$HOME/.steam/bin"
          ln -s ../.local/share/Steam "$HOME/.steam/steam"
        fi
      '';
    };
  };

  # --- Per-game Wine DPI (LogPixels) in Proton prefixes ---
  flake.modules.homeManager.steam = { config, lib, pkgs, ... }:
    let
      cfg = config.custom.protonDpi;
      mkDpiScript = appid: dpi: ''
        prefix="$HOME/.local/share/Steam/steamapps/compatdata/${appid}/pfx"
        if [ -d "$prefix" ]; then
          WINEPREFIX="$prefix" ${pkgs.wine64}/bin/wine reg add \
            "HKEY_CURRENT_USER\\Control Panel\\Desktop" \
            /v LogPixels /t REG_DWORD /d ${toString dpi} /f
        fi
      '';
    in {
      options.custom.protonDpi = lib.mkOption {
        type = lib.types.attrsOf lib.types.int;
        default = { };
        description = "Per-Steam-appid Wine DPI (LogPixels) overrides, applied on home-manager activation";
      };

      config.home.activation.protonDpi = lib.hm.dag.entryAfter [ "writeBoundary" ] (
        lib.concatStringsSep "\n" (lib.mapAttrsToList mkDpiScript cfg)
      );

      config.custom.protonDpi."2105600" = 192; # Larger loading window for RPG Stories
      #config.custom.protonDpi."2105600" = 96; # Default setting
      #96	100%
      #120	125%
      #144	150%
      #168	175%
      #192	200%
      #216	225%
      #240	250%
      #288	300%
    };
}
