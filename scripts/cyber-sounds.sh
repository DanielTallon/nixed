#!/usr/bin/env bash
# cyber-sounds: control the desktop sounds (modules/desktop/cyber-sounds.nix):
# console beeps while typing and Cyberpunk window sounds.
# Usage: cyber-sounds [on|off|toggle|status]   (no argument = toggle)
#        cyber-sounds pitch [up|down|reset|N]  (no argument = show it)
# "off" lasts until you turn it back on, across logins and reboots: it leaves
# a flag file that keeps niri-sounds from starting with Niri.
# "pitch" moves the typing beeps up or down a semitone at a time, between
# PITCH_MIN and PITCH_MAX, and plays a sample at the new pitch. It's saved, so
# it stays across logins too. KEY_SOUNDS, KEY_VOLUME and the PITCH_* values
# are set by cyber-sounds.nix.
set -euo pipefail

state="${XDG_STATE_HOME:-$HOME/.local/state}/cyber-sounds"
flag="$state/off"           # path also in cyber-sounds.nix (ConditionPathExists)
pitch_file="$state/pitch"   # path also in cyber-sounds.nix (cyber-keys)
unit=niri-sounds.service

tell() {
  echo "$1"
  # The hint makes repeated pitch presses replace one notification
  # instead of stacking up, where the notification server supports it.
  notify-send -a "Cyber sounds" -i audio-volume-high \
    -h string:x-canonical-private-synchronous:cyber-sounds "$1" || true
}

sounds_on() {
  rm -f "$flag"
  # niri-sounds needs Niri; in Plasma it would just fail and retry.
  if systemctl --user -q is-active niri.service; then
    systemctl --user start "$unit"
    tell "Cyber sounds on"
  else
    tell "Cyber sounds on from the next Niri session"
  fi
}

sounds_off() {
  mkdir -p "$state"
  touch "$flag"
  # Stopping niri-sounds also stops the key clicks (its ExecStopPost).
  systemctl --user stop "$unit"
  tell "Cyber sounds off"
}

current_pitch() {
  local p
  p=$(cat "$pitch_file" 2>/dev/null || true)
  if [[ $p =~ ^-?[0-9]+$ ]] && (( p >= PITCH_MIN && p <= PITCH_MAX )); then
    echo "$p"
  else
    echo "$PITCH_DEFAULT"
  fi
}

set_pitch() {
  local new=$1
  (( new < PITCH_MIN )) && new=$PITCH_MIN
  (( new > PITCH_MAX )) && new=$PITCH_MAX
  mkdir -p "$state"
  echo "$new" > "$pitch_file"
  # Restarts the key sounds only if they're running (not off, not in a game).
  systemctl try-restart --no-ask-password cyber-keys.service || true
  local note=""
  (( new == PITCH_MIN )) && note=" (lowest)"
  (( new == PITCH_MAX )) && note=" (highest)"
  (( new == PITCH_DEFAULT )) && note=" (default)"
  tell "Key pitch $new$note"
  pw-play --volume "$KEY_VOLUME" "$KEY_SOUNDS/$new/1c-1.wav" || true
}

pitch_cmd() {
  local now
  now=$(current_pitch)
  case "${1:-}" in
    "") echo "$now (default $PITCH_DEFAULT, range $PITCH_MIN to $PITCH_MAX)" ;;
    up) set_pitch $(( now + 1 )) ;;
    down) set_pitch $(( now - 1 )) ;;
    reset) set_pitch "$PITCH_DEFAULT" ;;
    *)
      if [[ $1 =~ ^-?[0-9]+$ ]]; then
        set_pitch "$1"
      else
        echo "usage: cyber-sounds pitch [up|down|reset|N]  (N from $PITCH_MIN to $PITCH_MAX)" >&2
        exit 2
      fi
      ;;
  esac
}

case "${1:-toggle}" in
  on) sounds_on ;;
  off) sounds_off ;;
  toggle)
    if [[ -e $flag ]]; then sounds_on; else sounds_off; fi
    ;;
  status)
    if [[ -e $flag ]]; then
      echo "off"
    elif systemctl --user -q is-active "$unit"; then
      echo "on"
    else
      echo "on, but not running (only runs in Niri)"
    fi
    echo "key pitch $(current_pitch)"
    ;;
  pitch) pitch_cmd "${2:-}" ;;
  *)
    echo "usage: cyber-sounds [on|off|toggle|status|pitch [up|down|reset|N]]" >&2
    exit 2
    ;;
esac
