# /.dotfiles/modules/desktop/ghostty.nix
# Ghostty itself is set up in ghostty/_home/, which scripts/sync-rice.sh also
# copies to nix-packages for other distros. This adds what's only for here.
{
  flake.modules.homeManager.ghostty = {
    imports = [ ./ghostty/_home ];

    # Meta+Return opens Ghostty (Niri's Mod+Return is set to match in
    # niri/config.kdl). Ctrl+Alt+T still opens Konsole (konsole.nix).
    programs.plasma.shortcuts."services/com.mitchellh.ghostty.desktop"."_launch" = [ "Meta+Return" ];
  };
}
