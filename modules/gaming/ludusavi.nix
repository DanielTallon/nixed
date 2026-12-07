# /.dotfiles/modules/gaming/ludusavi.nix
# Game save backups with Ludusavi. A daily systemd user timer (catches up
# after the PC was off) backs up every save Ludusavi's manifest knows about:
# Steam games and their Proton prefixes, Heroic, Bottles, and native games.
#
# Backups: ~/.local/state/backups/ludusavi, one zip per game.
# Restore: open Ludusavi > Restore mode, pick the game, Restore.
#   Or from a terminal: ludusavi restore "The Witcher 3: Wild Hunt"
# Run a backup now: systemctl --user start ludusavi
# Last run's log:   journalctl --user -u ludusavi
#
# config.yaml is written by Nix, so changes made in Ludusavi's settings
# screen don't stick. Change them here instead.
{
  flake.modules.homeManager.ludusavi = { config, ... }:
  let
    backupDir = "${config.xdg.stateHome}/backups/ludusavi";
  in
  {
    services.ludusavi = {
      enable = true;
      backupNotification = true;
      settings = {
        manifest.url = "https://raw.githubusercontent.com/mtkennerly/ludusavi-manifest/master/data/manifest.yaml";
        theme = "dark";
        # Steam's other libraries (~/Games) are read from libraryfolders.vdf.
        roots = [
          { path = "${config.xdg.dataHome}/Steam"; store = "steam"; }
          { path = "${config.xdg.configHome}/heroic"; store = "heroic"; }
          { path = "${config.xdg.dataHome}/bottles/bottles/*"; store = "otherWine"; }
        ];
        backup = {
          path = backupDir;
          format = {
            chosen = "zip";
            zip.compression = "deflate";
          };
          # Up to 2 full backups, each followed by up to 6 smaller backups
          # holding only what changed: about two weeks of daily history, so
          # a save that broke a few days ago can still be rolled back.
          retention = {
            full = 2;
            differential = 6;
          };
        };
        restore.path = backupDir;
      };
    };
  };
}
