# Ghostty with Ctrl+mouse wheel zoom; see default.nix.
{ pkgs }:
pkgs.ghostty.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ./ghostty-ctrl-scroll-zoom.patch ];
})
