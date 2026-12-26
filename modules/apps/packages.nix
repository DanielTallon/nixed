# /.dotfiles/modules/apps/packages.nix
# General apps and tools that don't belong to a feature of their own. When a
# package needs config to go with it, give it its own file instead.
{
  # NOTE:`pkgs-unstable` is the nixos-unstable channel on both hosts. On the
  # unstable branch, it's the same nixpkgs as the base `pkgs`, so it changes nothing
  # there. On nixos-stable (base `pkgs` = 26.11) it's the real opt-in:
  # `pkgs-unstable.somePackage` for the occasional package you want off unstable.

  flake.modules.nixos.packages = { config, lib, pkgs, pkgs-stable, pkgs-unstable, inputs, ... }:
  let
    system = pkgs.stdenv.hostPlatform.system;
    nix-packages = inputs.nix-packages.packages.${system};
    #zen-browser = inputs.zen-browser.packages.${system}.default;
  in
  {
    nixpkgs.overlays = [
      # FIX: Upscaler fails with "vkQueueSubmit failed -4" (NVRM Xid 109, CTX
      # SWITCH TIMEOUT) on the RTX 4070 SUPER.
      (_final: prev: {
        upscaler = prev.upscaler.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace upscaler/window.py \
              --replace-fail 'str(self.spin_scale.get_value()),' \
                             'str(self.spin_scale.get_value()), "-t", "128",'
          '';
        });
      })
    ];

    environment.systemPackages = with pkgs; [
#   (pkgs.hello.overrideAttrs (old: {
#     postInstall = "echo 'nixed-error test: failing on purpose'; exit 1";
#   }))

      # --- General ---
      #pkgs-unstable is default for desktop
      baobab
      drawy
      ffmpeg
      fzf
      gimp
      gpu-screen-recorder-gtk
      imagemagick
      jq
      lact
      onlyoffice-desktopeditors
      pkgs-stable.inetutils #Watch Star Wars with telnet towel.blinkenlights.nl
      pass
      pdfarranger
      plasmusic-toolbar
      py7zr
      tealdeer
      tree
#       usbimager #Used for flashing new ISOs on a USB
      usbutils
      wget
      xsettingsd
      xrdb
      xxd
      zenity

      # --- Music, Audio, Video ---
#       pkgs-stable.audacity
      spotdl
      deno # Required for spotdl: nix-shell -p spotdl URL
#       pkgs-stable.davinci-resolve #Vdeo Editing
#       pkgs-stable.openshot-qt #Video Editing
      parabolic
      kdePackages.kdenlive
#       pkgs-stable.obs-studio



      # --- Utilities ---
      dysk
      gearlever # AppImage manager: drag one in to install it with a menu entry
      gnome-disk-utility
      keepassxc
      pv
      upscaler
      unzip

      # --- My packages (DanielTallon/nix-packages) ---
      # boot-gardener and wallpaperpicker sit with the features that use them.
      # flow-desktop is with the slow-to-build packages below.
      nix-packages.kenku-fm
      nix-packages.jopdf # PDF editor/converter (unfree, from upstream's .deb)
      nix-packages.lgl-papercutter
      nix-packages.nti   # try programs without a rebuild: `nti` (list in ~/.config/nti/packages.nix)

      # --- System & Monitoring ---
      (pkgs.btop.override { cudaSupport = config.hasNvidia; }) #BTop (GPU stats on NVIDIA hosts)
      # Fails to build on unstable; NixOS/nixpkgs#607267 (merged) fixes it.
      # TODO: back to plain mission-center once that reaches nixos-unstable.
      pkgs-stable.mission-center

      # --- Notes & Recording ---
      obsidian
    ]
    # Not in any binary cache, so a fresh install would compile them: skipped
    # in the -firstboot build and added by the first normal `nh os switch`
    # (see firstBoot in modules/hosts.nix).
    ++ lib.optionals (!config.custom.firstBoot) [
      nix-packages.flow-desktop # registers the flow:// link handler too
      rustdesk-flutter          # Remote IT
    ];

    # --- AppImage support ---
    programs.appimage = {
      enable = true;
      binfmt = true;
    };
  };
}
