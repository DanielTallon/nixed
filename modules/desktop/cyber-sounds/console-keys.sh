#!/usr/bin/env bash
# Synthesizes the starship-console key beeps for bucklespring (cyber-keys in
# ../cyber-sounds.nix). Run at build time; nothing here is a recording.
# Usage: console-keys.sh OUTDIR   (needs sox on PATH)
#
# Writes one file per key, named <hex scancode>-1.wav (-1 = key down; there
# are no -0 key-up files, so releases are silent). Each key gets one of six
# notes, a D major pentatonic from D6 to D7, so typing plays a shifting run
# of tones; the same key always plays the same note. Enter is a rising
# two-note confirm, Backspace a falling one, Space a single lower note.
set -euo pipefail
out=$1
mkdir -p "$out"
tmp=$(mktemp -d)

notes=(1175 1319 1480 1760 1976 2349) # Hz: D6 E6 F#6 A6 B6 D7

# Moves every sound (keys, Enter, Backspace, Space) up or down this many
# semitones. 0 = the notes as written above; -5 puts them a fourth lower.
shift_semitones=-5

# Pure sine blip: 2 ms fade in, 35 ms fade out.
tone() { # frequency seconds outfile
  local freq
  freq=$(awk -v f="$1" -v s="$shift_semitones" 'BEGIN { printf "%.1f", f * 2 ^ (s / 12) }')
  sox -n -r 48000 -b 16 -c 1 "$3" synth "$2" sine "$freq" fade q 0.002 "$2" 0.035 gain -n -10
}

two_notes() { # first second outfile
  tone "$1" 0.045 "$tmp/1.wav"
  tone "$2" 0.06 "$tmp/2.wav"
  sox "$tmp/1.wav" "$tmp/2.wav" "$3"
}

for code in $(seq 1 127); do
  tone "${notes[$(( (code * 7) % 6 ))]}" 0.055 "$out/$(printf '%02x' "$code")-1.wav"
done
two_notes 1760 2349 "$out/1c-1.wav" # Enter: A6 up to D7
two_notes 1480 1175 "$out/0e-1.wav" # Backspace: F#6 down to D6
tone 880 0.07 "$out/39-1.wav"        # Space: A5

rm -r "$tmp"
