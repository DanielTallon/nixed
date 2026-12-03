# /.dotfiles/modules/system/networking.nix
# NetworkManager, Avahi, encrypted DNS and LocalSend.
{
  flake.modules.nixos.networking = { config, pkgs, lib, username, ... }: {
    networking.networkmanager.enable = true;
    users.users.${username}.extraGroups = [ "networkmanager" ];

    # Lets devices on local network find each other and their services without DNS server.
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      settings.publish = {
        disable-publishing = false;
        publish-workstation = true;
        publish-hinfo = true;
      };
    };

    # --- DNS ---
    # Use Cloudflare/Google for every lookup instead of whatever DNS the
    # network hands out, so a filtering DNS server (at work) is never asked.
    # Lookups go through systemd-resolved over DNS-over-TLS (port 853), which
    # also gets past networks that intercept plain DNS on port 53.
    # "opportunistic" falls back to plain DNS to these same servers if a
    # network blocks 853; "true" would refuse instead and leave you offline.
    # Local names still work: Avahi handles .local, and Tailscale's MagicDNS
    # registers itself with resolved.
    # Don't pass the network's DNS servers on to resolved. mkForce because
    # enabling resolved sets this to "systemd-resolved" itself.
    networking.networkmanager.dns = lib.mkForce "none";
    # dns = "none" only covers resolv.conf. NetworkManager still hands each
    # connection's DNS to resolved directly unless this is off too.
    networking.networkmanager.settings.main.systemd-resolved = false;
    services.resolved = {
      enable = true;
      settings.Resolve = {
        DNS = [
          "1.1.1.1#cloudflare-dns.com"
          "1.0.0.1#cloudflare-dns.com"
          "8.8.8.8#dns.google"
          "8.8.4.4#dns.google"
        ];
        FallbackDNS = [ ]; # no servers beyond the ones above
        DNSOverTLS = "opportunistic";
        Domains = [ "~." ]; # send every domain to the servers above
        MulticastDNS = false; # Avahi does mDNS
      };
    };

    # Clear a PID file left behind by a crashed instance before starting
    systemd.services.avahi-daemon.serviceConfig = {
      ExecStartPre = [ "-${pkgs.coreutils}/bin/rm -f /run/avahi-daemon/pid" ];
      Restart = "on-failure";
    };

    # --- LocalSend ---
    # Opens TCP/UDP 53317 so phones can find this PC and send files to it.
    # Left out of the -firstboot build: on unstable the overlay below makes
    # it a local Flutter compile (see firstBoot in modules/hosts.nix).
    programs.localsend = {
      enable = !config.custom.firstBoot;
      openFirewall = true;
    };

    # FIX: localsend 1.18.0 won't start ("libz.so.1: cannot open shared object
    # file") because the main binary needs zlib but doesn't have it on its
    # library path. nixpkgs#585411 added `runtimeDependencies = [ zlib ]`, but
    # the Dart fixup hook writes that path into the wrapper with literal "
    # characters around it (LD_LIBRARY_PATH='"/nix/store/...-zlib/lib"'),
    # so the loader still can't find it. This wraps the cached package once
    # more with a correct zlib path, so nothing has to be compiled locally.
    # TODO: delete this overlay once `localsend_app` starts without it, i.e.
    # once build-dart-application/hooks/dart-fixup-hook.sh stops quoting
    # APPLICATION_LD_LIBRARY_PATH.
    nixpkgs.overlays = [
      (_final: prev: {
        # 1.18.0+ only: 26.05's localsend 1.17.0 starts fine.
        localsend =
          if prev.stdenv.hostPlatform.isLinux
            && prev.lib.versionAtLeast prev.localsend.version "1.18.0" then
            prev.symlinkJoin {
              inherit (prev.localsend) name pname version meta passthru;
              paths = [ prev.localsend ];
              nativeBuildInputs = [ prev.makeWrapper ];
              # Reuse the zlib localsend was built against (prev.zlib is a
              # different store path here and would be compiled locally).
              postBuild = ''
                wrapProgram $out/bin/localsend_app \
                  --prefix LD_LIBRARY_PATH : ${prev.lib.makeLibraryPath (
                    prev.localsend.runtimeDependencies or [ (prev.lib.getLib prev.zlib) ]
                  )}
              '';
            }
          else
            prev.localsend;
      })
    ];
  };
}
