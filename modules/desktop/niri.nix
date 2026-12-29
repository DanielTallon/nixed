# /.dotfiles/modules/desktop/niri.nix
# Niri (scrollable-tiling Wayland compositor) with the Noctalia shell, the
# default session: SDDM signs in to Niri. Plasma is still installed; pick
# "Plasma" at the SDDM login screen to use it.
# Both hosts (modules/hosts.nix).
#
# KDE apps (Kate, Konsole, Dolphin, ...) run as-is and keep their settings;
# they're pointed at the Plasma theme so they look the same in both sessions.
# The wallpaper is drawn by the wallpaper picker, not Noctalia.
#
# To drop it: remove this file and its line in modules/hosts.nix, then
# nh os switch. Leftovers in ~/.config/noctalia and ~/.local/state/noctalia
# can be deleted by hand, and so can the noctalia/ and niri/ folders next to
# this file.
{ config, inputs, ... }:
let
  hmModule = config.flake.modules.homeManager.niri;
in
{
  flake.modules.nixos.niri = { config, lib, pkgs, username, ... }:
  {
    programs.niri.enable = true;

    # Patched: fullscreen windows stay see-through, and close animations stay
    # put on screen. The patches, and when to drop them, are in nix-packages'
    # niri-noctalia/niri.nix, shared with the version for other distros.
    # Its test suite is skipped: it compiles niri a second time.
    programs.niri.package = (inputs.nix-packages.lib.niriNoctalia.niri { inherit pkgs; }).overrideAttrs {
      doCheck = false;
    };

    # --- Niri is the default session ---
    # The session SDDM preselects. Set back to "plasma" to make
    # Plasma the default again.
    services.displayManager.defaultSession = "niri";

    # --- Secrets: KWallet in both sessions ---
    # The niri module turns on GNOME Keyring, whose PAM hook would start it
    # in Plasma too, where it competes with KWallet for the secrets service.
    services.gnome.gnome-keyring.enable = false;

    # Opens KWallet with the password typed at SDDM (see plasma.nix). This
    # helper hands that password to the wallet; Plasma's session starts its
    # own copy (plasma-kwallet-pam), Niri's doesn't, so without this the
    # wallet still asks under Niri. It finds the password through
    # PAM_KWALLET5_LOGIN, which niri-session imports into systemd with the
    # rest of the login environment.
    # A separate unit on purpose: defining plasma-kwallet-pam here would
    # write an /etc unit that hides the package's whole one (no ExecStart).
    systemd.user.services.niri-kwallet-pam = {
      description = "Unlock KWallet from the SDDM password (Niri)";
      wantedBy = [ "niri.service" ];
      partOf = [ "niri.service" ];
      after = [ "niri.service" ];
      serviceConfig = {
        ExecStart = "${pkgs.kdePackages.kwallet-pam}/libexec/pam_kwallet_init";
        Type = "simple";
        Slice = "background.slice";
        Restart = "no";
      };
    };

    # --- Portals for the Niri session ---
    # GNOME's portal does screen sharing (KDE's only works inside Plasma);
    # file dialogs stay KDE's and secrets KWallet's, as in Plasma. Plasma's
    # own portal settings in plasma.nix are separate and unchanged.
    programs.niri.useNautilus = false;
    xdg.portal.config.niri = {
      "org.freedesktop.impl.portal.FileChooser" = lib.mkForce "kde";
      "org.freedesktop.impl.portal.Secret" = lib.mkForce "kwallet";
    };

    # --- Noctalia: bar, launcher, notifications, control center ---
    # Started only with Niri. Its default target, graphical-session.target,
    # is reached by Plasma too and would put a second panel over Plasma's.
    programs.noctalia = {
      enable = true;
      systemd.enable = true;
      systemd.target = "niri.service";
    };
    # Apps started from Noctalia's launcher run inside noctalia.service and get
    # its environment, not the environment block in niri/config.kdl. Without
    # these, Qt apps (KCalc etc.) fall back to light Breeze, not kdeglobals.
    systemd.user.services.noctalia.environment = {
      QT_QPA_PLATFORMTHEME = "kde";
      XDG_MENU_PREFIX = "plasma-";
    };
    # systemd-oomd: kill the bar (and the apps it launched) only as a last
    # resort when memory runs out. See modules/system/zram.nix.
    systemd.user.services.noctalia.serviceConfig.ManagedOOMPreference = "avoid";
    # KDE's portal draws the Open/Save dialogs for every app. It's started by
    # D-Bus/systemd, not by niri, so it misses the variable above too and
    # draws them in light Breeze instead of the kdeglobals color scheme.
    # A drop-in: the unit itself comes from the package via the system profile.
    systemd.user.services.plasma-xdg-desktop-portal-kde = {
      overrideStrategy = "asDropin";
      environment.QT_QPA_PLATFORMTHEME = "kde";
    };
    # Same for Dolphin when an app asks D-Bus to show a file (the screenshot
    # tool's "open folder", browsers' "show in folder"): D-Bus starts it as
    # plasma-dolphin.service, whose windows were light Breeze without this.
    systemd.user.services.plasma-dolphin = {
      overrideStrategy = "asDropin";
      # Otherwise NixOS writes a PATH of just coreutils/grep/sed/systemd into
      # the drop-in, and Dolphin could no longer open files in other apps.
      path = lib.mkForce [ ];
      environment = {
        QT_QPA_PLATFORMTHEME = "kde";
        XDG_MENU_PREFIX = "plasma-";
      };
    };

    environment.systemPackages = [
      pkgs.xwayland-satellite # X11 apps (Steam, older games); niri starts it on demand
      # GUI config editor; saves to niri/config.kdl in this repo.
      pkgs.nirimod
    ]
    # app-volume (Mod+Alt+Up/Down/M), screen-record (Shift+Print) and
    # display-mode (projector, Mod+P), for the keybinds in niri/config.kdl.
    # From nix-packages (niri-noctalia/tools.nix).
    ++ lib.attrValues (inputs.nix-packages.lib.niriNoctalia.tools {
      inherit pkgs;
      niri = [ config.programs.niri.package ];
    });

    # Installs gpu-screen-recorder with the setcap wrapper it needs to capture
    # a monitor without a portal prompt. Used by screen-record above.
    programs.gpu-screen-recorder.enable = true;

    home-manager.users.${username}.imports = [ hmModule ];
  };

  flake.modules.homeManager.niri = { config, lib, pkgs, ... }:
  let
    # Meta+C (centerExpand) and lone windows (loneWindowWide), see below.
    # The scripts are in nix-packages (niri-noctalia/width-tools.nix).
    widthTools = inputs.nix-packages.lib.niriNoctalia.widthTools {
      inherit pkgs;
      niri = "${pkgs.niri}/bin/niri";
    };
    # Fastest refresh rate and VRR for monitors, see below.
    autoRefresh = pkgs.writers.writePython3Bin "niri-auto-refresh" {
      flakeIgnore = [ "E501" ];
    } (builtins.readFile ./niri/auto-refresh.py);
  in
  {
    # --- A window alone on its workspace goes wide ---
    # Niri can't pick a width by how many windows a workspace has, so this
    # watches niri's event stream. Whenever a workspace is down to one tiled
    # window (it opened alone, or the others closed or moved away), that
    # window is set to the wide preset (2/3); always-center-single-column in
    # config.kdl puts it in the middle. When another window joins it, the wide
    # one goes back to normal (1/2). A window whose width was changed by hand
    # while it was wide is left alone from then on.
    systemd.user.services.niri-lone-window-wide = {
      Unit = {
        Description = "Widen a window that is alone on its Niri workspace";
        After = [ "niri.service" ];
        PartOf = [ "niri.service" ];
      };
      Service = {
        ExecStart = lib.getExe widthTools.loneWindowWide;
        Restart = "on-failure";
      };
      Install.WantedBy = [ "niri.service" ];
    };

    # --- Meta+C centers and widens; the width comes back afterwards ---
    # Niri can center a column or change its width, but a bind runs only one
    # action and nothing in niri puts a width back later. So Meta+C
    # (niri/config.kdl) runs niri-center-expand: it notes the column's width,
    # widens it to the next preset (what Meta+R would pick, but never
    # narrower: at the widest preset it just centers), and centers it. The
    # service below watches niri's event stream; once focus moves to another
    # column on that workspace, the window goes back to the width it had.
    # Focus on another workspace or monitor doesn't count: the column is
    # still centered there.
    home.packages = [ widthTools.centerExpand autoRefresh ];

    systemd.user.services.niri-center-expand = {
      Unit = {
        Description = "Put back the width of a column widened by Meta+C in Niri";
        After = [ "niri.service" ];
        PartOf = [ "niri.service" ];
      };
      Service = {
        ExecStart = "${lib.getExe widthTools.centerExpand} watch";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "niri.service" ];
    };

    # --- Monitors run at their fastest refresh rate, with VRR in games ---
    # Niri picks a monitor's preferred mode, often 60 Hz even on a faster
    # screen. This sets each external monitor to its fastest rate at that
    # resolution, plus on-demand VRR where supported. What outputs.kdl sets
    # wins. `niri-auto-refresh --dry-run` shows what it would do, and
    # `journalctl --user -u niri-auto-refresh` what it did.
    systemd.user.services.niri-auto-refresh = {
      Unit = {
        Description = "Set monitors to their fastest refresh rate in Niri";
        After = [ "niri.service" ];
        PartOf = [ "niri.service" ];
      };
      Service = {
        Environment = [ "NIRI=${pkgs.niri}/bin/niri" ];
        ExecStart = lib.getExe autoRefresh;
        Restart = "on-failure";
      };
      Install.WantedBy = [ "niri.service" ];
    };

    # --- Noctalia ---
    # Files in ~/.config/noctalia are the base config; changes made in
    # Noctalia's settings window go to its settings.toml and win.
    # The wallpaper picker draws the wallpaper, so Noctalia doesn't.

    # settings.toml is linked to noctalia/settings.toml in this repo (not
    # copied into the Nix store), so changes made in the settings window
    # land in ~/.dotfiles right away, ready to commit. Noctalia saves
    # through the link and reloads when the repo file is edited by hand.
    xdg.stateFile."noctalia/settings.toml".source =
      config.lib.file.mkOutOfStoreSymlink
        "${config.home.homeDirectory}/.dotfiles/modules/desktop/noctalia/settings.toml";

    xdg.configFile."noctalia/wallpaper.toml".text = ''
      [wallpaper]
      enabled = false
    '';

    # Bar, dock and desktop widgets. The audio visualizer replaces GLava
    # (which only runs in Plasma, see tauon/glava.nix): in the bar next to the
    # media widget, and as a desktop widget along the bottom of DP-1.
    xdg.configFile."noctalia/layout.toml".text = import ./noctalia/_layout.nix {
      vinyl = inputs.nix-packages.packages.${pkgs.stdenv.hostPlatform.system}.noctalia-vinyl;
    };

    # --- Niri ---
    # config.kdl is linked to niri/config.kdl in this repo (not copied into
    # the Nix store), so changes saved in NiriMod land in ~/.dotfiles right
    # away, ready to commit. NiriMod saves through the link (it writes to
    # the file the link points at), and niri reloads it live on save.
    # It includes niri/outputs.kdl, this machine's monitors, by its full path.
    xdg.configFile."niri/config.kdl".source =
      config.lib.file.mkOutOfStoreSymlink
        "${config.home.homeDirectory}/.dotfiles/modules/desktop/niri/config.kdl";

    # KDE's password prompt, for apps that ask for admin rights. Its autostart
    # entry is marked KDE-only, so it's started here for niri instead of from
    # config.kdl, which has to stay free of Nix store paths.
    systemd.user.services.niri-polkit-agent = {
      Unit = {
        Description = "KDE polkit authentication agent for Niri";
        After = [ "niri.service" ];
        PartOf = [ "niri.service" ];
      };
      Service = {
        ExecStart = "${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "niri.service" ];
    };
  };
}
