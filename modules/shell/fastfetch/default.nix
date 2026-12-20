# /.dotfiles/modules/shell/fastfetch/default.nix

# fastfetch, configured from a literal JSONC file
{ inputs, ... }:
{
  flake.modules.homeManager.fastfetch = { pkgs, lib, ... }:
    let
      # Kept in the repo: it used to be fetched through a GitHub camo proxy
      # link, which started answering 403 and broke fresh installs.
      # Original: https://i.imgur.com/6qFClA1.png
      logoImage = ./logo.png;
      # Glitch/cyberpunk NixOS snowflake, rendered at build time by
      # nix-packages' nixos-glitch-wallpaper (512 px, transparent).
      glitchLogo = pkgs.runCommand "nixos-glitch-logo.png" {
        nativeBuildInputs = [ inputs.nix-packages.packages.${pkgs.stdenv.hostPlatform.system}.nixos-glitch-wallpaper ];
      } ''
        nixos-glitch-wallpaper --logo "$out"
      '';
    in
    {
      programs.fastfetch.enable = true;
      xdg.configFile."fastfetch/config.jsonc".source = ./config.jsonc;
      xdg.configFile."fastfetch/logo.png".source = logoImage;
      xdg.configFile."fastfetch/logo-niri.png".source = glitchLogo;

      # Swap in the glitch logo under Niri; KDE and everything else keep logo.png
      programs.fish.functions.fastfetch = ''
        if test "$XDG_CURRENT_DESKTOP" = niri
          command fastfetch --logo ~/.config/fastfetch/logo-niri.png $argv
        else
          command fastfetch $argv
        end
      '';
    };
}
