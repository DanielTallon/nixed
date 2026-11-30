# /.dotfiles/modules/system/boot/bootloader.nix
# Limine bootloader config.
{
  flake.modules.nixos.bootloader = { config, lib, pkgs, inputs, ... }:
  let
    # Video splash: MP4 is split into PNG frames at build time and looped by a
    # Plymouth script. Theme + script from https://github.com/Muddyblack/NixOS (MIT).
    #   ticks: frames advance every N Plymouth refreshes (50 Hz): 2 = 25 fps, 3 = 16.7 fps, 6 = 8.3 fps.
    #          More fps = smoother, but proportionally bigger initrd and more RAM at boot.
    #   size: on-screen pixel size of each frame (drawn 1:1, centered on black)
    mkVideoTheme = { name, video, ticks ? 3, size ? "1920:1080" }:
      pkgs.stdenvNoCC.mkDerivation {
        pname = "plymouth-theme-${name}";
        version = "1.0";
        src = video;
        dontUnpack = true;
        nativeBuildInputs = [ pkgs.ffmpeg pkgs.optipng ];
        buildPhase = ''
          mkdir -p frames
          ffmpeg -i ${video} -vf 'fps=50/${toString ticks},scale=${size}:flags=lanczos' \
            frames/frame-%d.png -loglevel error
          optipng -quiet -o1 frames/*.png
        '';
        installPhase = ''
          themedir=$out/share/plymouth/themes/${name}
          mkdir -p "$themedir"
          cp frames/frame-*.png "$themedir/"
          frame_count=$(ls frames | wc -l)

          sed -e "s/FRAME_COUNT_PLACEHOLDER/$frame_count/" \
              -e "s/TICKS_PER_FRAME_PLACEHOLDER/${toString ticks}/" \
              ${./assets/plymouth/plymouth-theme.script} > "$themedir/${name}.script"
          cat ${./assets/plymouth/plymouth-ui.script} >> "$themedir/${name}.script"

          ${mkThemeFile name "Video boot splash: ${name}"}
        '';
      };

    mkThemeFile = name: description: ''
      cat > "$themedir/${name}.plymouth" <<EOF
      [Plymouth Theme]
      Name=${name}
      Description=${description}
      ModuleName=script

      [script]
      ImageDir=$themedir
      ScriptFile=$themedir/${name}.script
      EOF
    '';

    # Every theme name -> the package that provides it. Previews:
    #   adi1090x (~80 themes): https://github.com/adi1090x/plymouth-themes
    #   catppuccin-{latte,frappe,macchiato,mocha}: https://github.com/catppuccin/plymouth
    nixPackages = inputs.nix-packages.packages.${pkgs.stdenv.hostPlatform.system};

    adi1090xNames = builtins.attrNames
      (import "${pkgs.path}/pkgs/by-name/ad/adi1090x-plymouth-themes/shas.nix");
    plymouthThemes =
      lib.genAttrs adi1090xNames (name:
        pkgs.adi1090x-plymouth-themes.override { selected_themes = [ name ]; })
      // lib.listToAttrs (map (variant: {
        name = "catppuccin-${variant}";
        value = pkgs.catppuccin-plymouth.override { inherit variant; };
      }) [ "latte" "frappe" "macchiato" "mocha" ])
      // {
        snowflake = mkVideoTheme { name = "snowflake"; video = ./assets/plymouth/snowflake/snowflake.mp4; };
        # NixOS logo with a light chasing around the snowflake (and a glitch
        # version), from my nix-packages repo. Its README lists the settings;
        # tweak with .override { settings = { height = 300; glitch = 2; }; }.
        # height = 530: the same share of my 1440p screen as the default 400 is of 1080p.
        # `settings` replaces the package's own, so the glitch one repeats glitch = 2.
        nixos-chase = nixPackages.plymouth-nixos-chase.override {
          settings = { height = 530; };
        };
        nixos-chase-glitch = nixPackages.plymouth-nixos-chase-glitch.override {
          settings = { glitch = 2; height = 530; };
        };
      };
  in {
    options.plymouthTheme = lib.mkOption {
      type = lib.types.enum (builtins.attrNames plymouthThemes);
      default = "nixos-chase-glitch";
      description = "Plymouth boot splash theme (any adi1090x theme, catppuccin-<variant>, snowflake, nixos-chase, or nixos-chase-glitch). Only the selected one is built and put in the initrd.";
    };

    config = {
    boot.loader.efi.canTouchEfiVariables = true;

    boot.loader.limine = {
      enable = true;
      validateChecksums = true;
      maxGenerations = 7;

      extraConfig = ''
        timeout: 3
        remember_last_entry: yes
        term_font_scale: 2x2
      '';

      style = {
        wallpapers = [ ./assets/boot_wallpaper.png ];
        wallpaperStyle = "centered";
      };
    };

    boot.initrd.kernelModules = lib.optionals config.hasNvidia [ "nvidia" "nvidia_modeset" "nvidia_drm" "nvidia_uvm" ];
    boot.plymouth = {
      enable = true;
      # Switch with `plymouthTheme = "rings";` (or "snowflake" / "nixos-chase"). To add more adi1090x
      # themes (https://github.com/adi1090x/plymouth-themes), extend plymouthThemes above.
      theme = config.plymouthTheme;
      themePackages = [ plymouthThemes.${config.plymouthTheme} ];
    };
    boot.consoleLogLevel = 0;
#     boot.initrd.verbose = false;
    boot.kernelParams = [
      "quiet"
      "splash"
      "udev.log_level=3"
      "usbcore.autosuspend=-1"
    ];

    boot.tmp.cleanOnBoot = true;
    };
  };
}
