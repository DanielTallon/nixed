#!/usr/bin/env bash
# cyber-sounds: turn the Cyberpunk desktop sounds (modules/desktop/cyber-sounds.nix)
# on or off: key clicks and window/workspace sounds together.
# Usage: cyber-sounds [on|off|toggle|status]   (no argument = toggle)
# "off" lasts until you turn it back on, across logins and reboots: it leaves
# a flag file that keeps niri-sounds from starting with Niri.
set -euo pipefail

state="${XDG_STATE_HOME:-$HOME/.local/state}/cyber-sounds"
flag="$state/off" # path also in cyber-sounds.nix (ConditionPathExists)
unit=niri-sounds.service

tell() {
  echo "$1"
  notify-send -a "Cyber sounds" -i audio-volume-high "$1" || true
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
    ;;
  *)
    echo "usage: cyber-sounds [on|off|toggle|status]" >&2
    exit 2
    ;;
esac
