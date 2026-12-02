# /.dotfiles/modules/desktop/cyber-sounds.nix
# Desktop sounds on Niri: starship-console beeps while typing, and Cyberpunk
# 2077 UI blips for window open / close / move, the overview, screenshots
# and urgent windows (workspace switches are silent). Niri only; Plasma
# stays silent.
# Desktop only (modules/hosts.nix).
#
# The key beeps are synthesized at build time by cyber-sounds/console-keys.sh;
# no recordings. The .wav files next to this file (cyber-sounds/) are CD
# Projekt's, trimmed from The Sounds Resource's "Cyberpunk 2077 - UI" rip.
# They're not covered by this repo's LICENSE: fine on this machine, don't
# share them.
#   window opens           ui_main_menu_open_tab, glitched*   window-open.wav
#   window closes          ui_radial_menu_close    window-close.wav
#   window moves           ui_radial_menu_open, glitched*     window-move.wav
#   overview opens         ui_menu_full_screen_perk_espionage_start__01_Play  overview-open.wav
#   overview closes        ui_menu_full_screen_close_01_Play                  overview-close.wav
#   screenshot             ui_menu_map_pin_created screenshot.wav
#   urgent window          ui_popup_lore_open      urgent.wav
# *glitched: the first 30 ms played three times (stutter), then resampled
#  to 7 kHz and back with a little overdrive (sox).
#
# Two parts:
#   - niri-sounds (user service, starts with Niri) watches niri's event stream
#     and plays the window sounds with pw-play. While a game window has focus
#     it stays quiet and stops cyber-keys; it starts it again when focus
#     leaves the game. Stopping niri-sounds stops cyber-keys too.
#     `cyber-sounds off` / `cyber-sounds on` (scripts/cyber-sounds.sh) turns
#     both off or on, and off stays off across logins until turned back on.
#   - cyber-keys (system service, run as you) is bucklespring playing the
#     console beeps. Reading the keyboard needs the `input` group, which would
#     let anything running as you read every keystroke. So only this service
#     gets the group (SupplementaryGroups), not your account, and it can't
#     open network connections. A polkit rule lets you start and stop just
#     this unit without a password. Double-tap Scroll Lock to mute it.
#
# console-keys.sh writes a beep for every key, named by the key's scancode in
# hex; any key it misses falls back to 31-1.wav (bucklespring's
# --fallback-sound).
#
# To drop it: remove this file, the cyber-sounds/ folder and its line in
# modules/hosts.nix.
{ config, ... }:
let
  hmModule = config.flake.modules.homeManager.cyber-sounds;
  keysUnit = "cyber-keys.service";

  # Volumes: window sounds 0.0-1.0 (pw-play), key clicks 0-100 (bucklespring).
  windowVolume = "0.5";
  keyGain = "40";

  # Key beep pitch, in semitones from the notes in console-keys.sh. A set is
  # built for every step in this range; `cyber-sounds pitch up|down|reset|N`
  # picks one (saved in ~/.local/state/cyber-sounds/pitch). reset goes back
  # to the default.
  pitchMin = -17;
  pitchMax = 5;
  pitchDefault = -9;

  # Focused windows whose app_id starts with one of these count as games, as
  # do Wine/Proton windows whose app_id ends in .exe. Proton games under
  # Steam are steam_app_<id>; native games vary, so add theirs here.
  gameAppIds = [ "steam_app_" "gamescope" ];
in
{
  flake.modules.nixos.cyber-sounds = { lib, pkgs, username, ... }:
  let
    # Starship-console beeps, synthesized with sox at build time
    # (cyber-sounds/console-keys.sh), one folder per pitch: $out/-9 etc.
    # Change notes or tone in that script.
    keySounds = pkgs.runCommand "cyber-key-sounds" { nativeBuildInputs = [ pkgs.sox ]; } ''
      for pitch in $(seq ${toString pitchMin} ${toString pitchMax}); do
        bash ${./cyber-sounds/console-keys.sh} "$out/$pitch" "$pitch"
      done
    '';
  in {
    systemd.services.cyber-keys = {
      description = "Cyberpunk key sounds (bucklespring) for ${username}";
      # Started and stopped by niri-sounds, not at boot.
      serviceConfig = {
        User = username;
        SupplementaryGroups = [ "input" ];
        ExecStart = pkgs.writeShellScript "cyber-keys" ''
          # Plays through your PipeWire session, like any app you run.
          export XDG_RUNTIME_DIR=/run/user/$(id -u)
          # Pitch chosen with `cyber-sounds pitch`; anything that isn't a
          # built set falls back to the default.
          pitch=$(cat "$HOME/.local/state/cyber-sounds/pitch" 2>/dev/null || true)
          if [[ ! $pitch =~ ^-?[0-9]+$ || ! -d ${keySounds}/$pitch ]]; then
            pitch=${toString pitchDefault}
          fi
          # Short options: buckle's --help shows long names that don't all
          # work (--audi-path is really --audio-path; --stereo-width is
          # rejected). -f fallback sound, -g gain, -s 0 no stereo panning,
          # -p sound folder.
          exec ${lib.getExe' pkgs.bucklespring-libinput "buckle"} \
            -f -g ${keyGain} -s 0 -p ${keySounds}/$pitch
        '';
        Restart = "on-failure";
        RestartSec = 2;
        # Keystrokes stay on this machine: local sockets (PipeWire) and
        # netlink (udev, for keyboards plugged in later) only.
        RestrictAddressFamilies = [ "AF_UNIX" "AF_NETLINK" ];
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = "read-only";
        PrivateTmp = true;
      };
    };

    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.systemd1.manage-units" &&
            action.lookup("unit") == "${keysUnit}" &&
            subject.user == "${username}" &&
            (action.lookup("verb") == "start" || action.lookup("verb") == "stop" ||
             action.lookup("verb") == "try-restart")) {
          return polkit.Result.YES;
        }
      });
    '';

    # `cyber-sounds on|off|toggle|status|pitch` (no argument toggles)
    environment.systemPackages = [
      (pkgs.writeShellApplication {
        name = "cyber-sounds";
        runtimeInputs = with pkgs; [ systemd coreutils libnotify pipewire ];
        runtimeEnv = {
          KEY_SOUNDS = keySounds;
          KEY_VOLUME = toString (lib.toInt keyGain / 100.0);
          PITCH_MIN = toString pitchMin;
          PITCH_MAX = toString pitchMax;
          PITCH_DEFAULT = toString pitchDefault;
        };
        text = builtins.readFile ../../scripts/cyber-sounds.sh;
      })
    ];

    home-manager.users.${username}.imports = [ hmModule ];
  };

  flake.modules.homeManager.cyber-sounds = { lib, pkgs, ... }: {
    systemd.user.services.niri-sounds = {
      Unit = {
        Description = "Cyberpunk UI sounds for Niri window events";
        After = [ "niri.service" ];
        PartOf = [ "niri.service" ];
        # Left off by `cyber-sounds off` (scripts/cyber-sounds.sh); %S is ~/.local/state.
        ConditionPathExists = "!%S/cyber-sounds/off";
      };
      Service = {
        ExecStart = lib.getExe (pkgs.writers.writePython3Bin "niri-sounds" {
          flakeIgnore = [ "E501" ];
        } (builtins.readFile ./cyber-sounds/niri-sounds.py));
        Environment = [
          "NIRI=${lib.getExe pkgs.niri}"
          "PW_PLAY=${lib.getExe' pkgs.pipewire "pw-play"}"
          "SYSTEMCTL=${lib.getExe' pkgs.systemd "systemctl"}"
          "SOUNDS=${./cyber-sounds}"
          "VOLUME=${windowVolume}"
          "KEYS_UNIT=${keysUnit}"
          # Comma-separated: home-manager writes Environment= unquoted, so a
          # space would start a new (invalid) assignment.
          "GAME_APP_IDS=${lib.concatStringsSep "," gameAppIds}"
        ];
        ExecStopPost = "${lib.getExe' pkgs.systemd "systemctl"} stop --no-ask-password ${keysUnit}";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = [ "niri.service" ];
    };
  };
}
