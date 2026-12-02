# /.dotfiles/modules/desktop/update-notifier.nix
# A notification when a new NixOS stable release is out (nixpkgs' release-day
# tag, not the beta), with an Upgrade button. Upgrade opens Ghostty, moves
# nixpkgs-stable from nixos-YY.MM to the new release in flake.nix, relocks,
# and tests. If a test fails, flake.nix and flake.lock go back as they were.
# Nothing is switched or committed: look it over, then `nh os switch`.
# nix-packages' nixos-update-notifier, set up through its Home Manager module
# (homeModules.nixos-update-notifier, nixos-update-notifier/ there).
# Desktop only (modules/hosts.nix): machines on nixed get the new release
# when it's published there, through `nix run github:DanielTallon/nixed#update`.
#
# The tests:
#   nh os test       the desktop, whose pkgs-stable moves to the new release
#   the eval         the nixos-stable host, which runs on the release itself.
#                    Evaluating it catches renamed and removed options
#                    without compiling its patched niri.
# nix-packages has no test here; its CI builds it after a push.
#
# By hand: `nixos-update-notifier status`, `nixos-update-notifier upgrade --dry-run`.
{ inputs, ... }:
{
  flake.modules.nixos.updateNotifier = { username, ... }:
  let
    hmModule = { config, lib, ... }: {
      imports = [ inputs.nix-packages.homeModules.nixos-update-notifier ];

      services.nixos-update-notifier = {
        enable = true;
        terminal = [ (lib.getExe config.programs.ghostty.package) "-e" ];
        flakes = [
          {
            path = "~/.dotfiles";
            commands = [
              "nh os test"
              "nix eval --raw .#nixosConfigurations.nixos-stable.config.system.build.toplevel.drvPath"
            ];
          }
          { path = "~/Develop/nix-packages"; }
        ];
      };
    };
  in
  {
    home-manager.users.${username}.imports = [ hmModule ];
  };
}
