# /.dotfiles/modules/system/audio.nix
# PipeWire (with PulseAudio/ALSA shims) and the audio tools. JACK apps run
# through PipeWire with `pw-jack <app>` (e.g. `pw-jack ardour`). The global
# `jack.enable` shim is deprecated: it puts PipeWire's libjack on everyone's
# LD_LIBRARY_PATH.
{
  flake.modules.nixos.audio = { lib, pkgs, ... }:
  let
    arctisVolume = pkgs.writeShellApplication {
      name = "arctis-volume";
      runtimeInputs = with pkgs; [ alsa-utils coreutils gnused ];
      text = ''
        ctl="name=PCM Playback Volume"
        for _ in {1..12}; do
          sleep 0.5
          # Fails once the headset is unplugged; it also reconnects once by
          # itself on every plug-in, which starts this again.
          info=$(amixer -c "$1" cget "$ctl" 2>/dev/null) || exit 0
          max=$(sed -n '/type=INTEGER/s/.*,max=\([0-9]*\).*/\1/p' <<< "$info")
          now=$(sed -n 's/.*: values=//p' <<< "$info")
          l=''${now%%,*} r=''${now##*,}
          # Still at full volume: WirePlumber hasn't restored it yet.
          if (( l == max || l == 0 || r == 0 )); then continue; fi
          amixer -q -c "$1" cset "$ctl" "$((l - 1)),$((r - 1))" || exit 0
          amixer -q -c "$1" cset "$ctl" "$l,$r" || exit 0
        done
      '';
    };
  in {
    services.pulseaudio.enable = false;
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      wireplumber.enable = true;
    };

    # Stop WirePlumber polling for cameras through libcamera
    services.pipewire.wireplumber.extraConfig."10-disable-libcamera" = {
      "wireplumber.profiles".main."monitor.libcamera" = "disabled";
    };

    # Let the logged-in user change headset settings without sudo
    services.udev.packages = [ pkgs.headsetcontrol ];

    # The Arctis Nova 3 starts at full volume and ignores the volume
    # WirePlumber restores right after plug-in, so it stays loud until the
    # volume changes. Resend it for the first few seconds. The kernel skips
    # writes that change nothing, hence one step (0.4 dB) down and back.
    services.udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="sound", KERNEL=="controlC*", ATTRS{idVendor}=="1038", ATTRS{idProduct}=="12ec", TAG+="systemd", ENV{SYSTEMD_WANTS}+="arctis-volume@%n.service"
    '';
    systemd.services."arctis-volume@" = {
      description = "Resend the Arctis Nova 3 volume (sound card %i)";
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${lib.getExe arctisVolume} %i";
        DynamicUser = true;
        SupplementaryGroups = [ "audio" ];
      };
    };

    environment.systemPackages = with pkgs; [
      easyeffects
      headsetcontrol
      pipewire.jack # pw-jack, for the occasional JACK-only app
    ];
  };
}
