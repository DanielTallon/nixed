# /.dotfiles/modules/desktop/ghostty.nix
# Ghostty set up to match konsole.nix (same font, colors, opacity/blur,
# padding, window size, no chrome). Fish, Oh My Posh, aliases and functions
# live in the shell, so they come along on their own.
{
  flake.modules.homeManager.ghostty = { pkgs, ... }: {
    programs.ghostty = {
      enable = true; # also installs the package
      enableFishIntegration = true;

      # Ctrl+mouse wheel zooms (font size +/-1pt per notch), like Konsole.
      # Ghostty 1.4 can't bind the wheel in its config, so this is a local
      # patch to its scroll handler. Ctrl+0 still resets the size. It means
      # Ghostty builds from source; if an update fails to apply the patch,
      # delete this `package` line to go back to stock Ghostty.
      package = pkgs.ghostty.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./ghostty/ghostty-ctrl-scroll-zoom.patch ];
      });

      # Same colors as Konsole's BreezeTransparent scheme (konsole.nix),
      # converted from R,G,B to hex. Konsole's Color0-7 -> palette 0-7,
      # Color0-7Intense -> palette 8-15. Ghostty has no "faint" variants.
      themes.BreezeTransparent = {
        background = "232627";
        foreground = "fcfcfc";
        palette = [
          "0=#232627"
          "1=#7f8c8d"
          "2=#11d116"
          "3=#f67400"
          "4=#1d99f3"
          "5=#9b59b6"
          "6=#1abc9c"
          "7=#fcfcfc"
          "8=#7f8c8d"
          "9=#c0392b"
          "10=#1cdc9a"
          "11=#fdbc4b"
          "12=#3daee9"
          "13=#8e44ad"
          "14=#16a085"
          "15=#ffffff"
        ];
      };

      # Noctalia's colors (~/.config/noctalia/colors.json): surface/onSurface
      # for background/foreground, error/tertiary/primary/secondary for
      # red/green/yellow/blue, onSurfaceVariant for the dark gray (palette 8)
      # that nh's build display uses for borders and labels. Noctalia has no
      # cyan or magenta, so those are matching neon tones. Palette 9-15 are
      # lighter versions of 1-7. Red and green differ a lot in brightness
      # (mint is light, red is mid-tone), not just in hue. Fixed values: if
      # Noctalia's palette changes, copy the new colors.json values in here.
      themes.Noctalia = {
        background = "070722";
        foreground = "f3edf7";
        palette = [
          "0=#11112d"
          "1=#fd4663"
          "2=#9bfece"
          "3=#fff59b"
          "4=#a9aefe"
          "5=#e59bff"
          "6=#7be6ff"
          "7=#c9c6e3"
          "8=#7c80b4"
          "9=#ff7a8f"
          "10=#c4ffe4"
          "11=#fffac8"
          "12=#ccd0ff"
          "13=#f2c4ff"
          "14=#b0f2ff"
          "15=#ffffff"
        ];
      };

      settings = {
        theme = "Noctalia"; # "BreezeTransparent" for the old Konsole look
        bold-color = "#ccd0ff"; # light Noctalia lavender (was Konsole's #3daee9)
        # Faint text (dix's unchanged package names, etc.) at 80% instead of
        # Ghostty's default 50%, so it stays readable.
        faint-opacity = 0.8;

        font-family = "JetBrainsMono Nerd Font";
        font-size = 13;

        # Konsole: Opacity = 0.75, Blur = true. Blur strength still comes
        # from kwin.effects.blur.strength in plasma.nix.
        background-opacity = 0.75;
        background-blur = true;

        window-padding-x = 10; # Konsole TerminalMargin
        window-padding-y = 10;
        window-width = 151; # Konsole TerminalColumns
        window-height = 43; # Konsole TerminalRows

        scrollbar = "never"; # Konsole ScrollBarPosition = 2 (hidden)
        window-decoration = "none"; # like the "Konsole borderless" KWin rule in plasma.nix
        # (on niri, the matching window-rule in niri/config.kdl keeps it see-through)

        # Close right away, even with a command still running, like Konsole.
        confirm-close-surface = false;

        # F11 = fullscreen, like Konsole (Ctrl+Enter is Ghostty's default for
        # it too). Stays see-through on niri thanks to the backdrop patch in
        # niri.nix; under stock niri the fullscreen backdrop is solid black.
        keybind = [ "f11=toggle_fullscreen" ];

        # Neon bloom: bright text glows in its own color. Knobs (glow size,
        # brightness, optional scanlines) are at the top of the shader file.
        # Remove these two lines to turn it off.
        custom-shader = "${./ghostty/bloom.glsl}";
        custom-shader-animation = false; # static effect: only redraw when the terminal changes
      };
    };

    # Meta+Return opens Ghostty (Niri's Mod+Return is set to match in
    # niri/config.kdl). Ctrl+Alt+T still opens Konsole (konsole.nix).
    programs.plasma.shortcuts."services/com.mitchellh.ghostty.desktop"."_launch" = [ "Meta+Return" ];
  };
}
