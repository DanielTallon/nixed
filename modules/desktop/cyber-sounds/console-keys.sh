#!/usr/bin/env bash
# Synthesizes the starship-console key beeps for bucklespring (cyber-keys in
# ../cyber-sounds.nix). Run at build time, once per pitch; nothing here is a
# recording.
# Usage: console-keys.sh OUTDIR SEMITONES   (needs sox on PATH)
#   SEMITONES moves every sound up or down from the notes written below:
#   0 = as written, -12 = an octave lower. `cyber-sounds pitch` picks which
#   of the built sets is used.
#
# Writes one file per key, named <hex scancode>-1.wav (-1 = key down; there
# are no -0 key-up files, so releases are silent). Each key gets one of six
# notes, a D major pentatonic from D6 to D7, so typing plays a shifting run
# of tones; the same key always plays the same note. Enter is a rising
# two-note confirm, Backspace a falling one, Space a single lower note.
# The six notes are made once and each key's file links to its note.
set -euo pipefail
out=$1
shift_semitones=$2
mkdir -p "$out"
tmp=$(mktemp -d)

notes=(1175 1319 1480 1760 1976 2349) # Hz: D6 E6 F#6 A6 B6 D7

# Pure sine blip: 2 ms fade in, 35 ms fade out.
tone() { # frequency seconds outfile
  local freq
  freq=$(awk -v f="$1" -v s="$shift_semitones" 'BEGIN { printf "%.1f", f * 2 ^ (s / 12) }')
  sox -n -r 48000 -b 16 -c 1 "$3" synth "$2" sine "$freq" fade q 0.002 "$2" 0.035 gain -n -10
}

two_notes() { # first second outfile
  tone "$1" 0.045 "$tmp/1.wav"
  tone "$2" 0.06 "$tmp/2.wav"
  # -t wav: sox_ng 14.8.1 takes a WAV with byte 256 = 0x84 for an ACT file.
  sox -t wav "$tmp/1.wav" -t wav "$tmp/2.wav" "$3"
}

for i in "${!notes[@]}"; do
  tone "${notes[$i]}" 0.055 "$out/note$i.wav"
done
for code in $(seq 1 127); do
  ln -s "note$(( (code * 7) % 6 )).wav" "$out/$(printf '%02x' "$code")-1.wav"
done
rm "$out/1c-1.wav" "$out/0e-1.wav" "$out/39-1.wav"
two_notes 1760 2349 "$out/1c-1.wav" # Enter: A6 up to D7
two_notes 1480 1175 "$out/0e-1.wav" # Backspace: F#6 down to D6
tone 880 0.07 "$out/39-1.wav"        # Space: A5

rm -r "$tmp"
