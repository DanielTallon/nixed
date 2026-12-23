# Noctalia's base layout: bar, dock and desktop widgets, as TOML. Written to
# ~/.config/noctalia/layout.toml by niri.nix, and copied to nix-packages for
# other distros by scripts/sync-rice.sh. `vinyl` is the Vinyl plugin.
{ vinyl }:
''
      [bar.default]
#       position = "bottom"
      position = "top"
      thickness = 40        # bar height in pixels
      font_scale = 1.5      # text size on this bar
      scale = 1.1           # icons and widgets on this bar
      start = [ "launcher", "wallpaper", "workspaces" ]
      center = [ "clock" ]
      end = [
          "audio_visualizer",
          "media",
          "tray",
          "notifications",
          "clipboard",
          "network",
          "bluetooth",
          "volume",
          "brightness",
          "battery",
          "control-center",
          "session"
      ]
      [widget.clock]
        format = "{:%a, %b %-d  %-I:%M %p}"  # Mon, Nov 2  9:15 PM
      [widget.network]
        show_label = false  # icon only, no Wi-Fi network name
      [widget.tray]
        hidden = [ "blueman" ]  # Noctalia's bluetooth widget covers it
      [widget.media.actions]
        # Click the song in the bar: the Vinyl player (turning cover, equalizer)
        left = "panel-toggle danieltallon/vinyl:player"

      # Defaults for the laptop and other nixed machines. The desktop's
      # settings.toml overrides these (manual address, 300px visualizers),
      # and publish-nixed.sh strips those overrides from the public copy, so
      # updates on the laptop always land back on these values.
      [location]
      auto_locate = true  # weather location from IP
      [widget.audio_visualizer]
        width = 180
      [widget.audio_visualizer_right]
        type = "audio_visualizer"
        width = 180

      # Vinyl, a Noctalia plugin from nix-packages (noctalia-vinyl/)
      [plugins]
      enabled = [ "danieltallon/vinyl" ]

      [[plugins.source]]
      name     = "nix-packages"
      kind     = "path"
      location = "${vinyl}/share/noctalia/plugins"
      enabled  = true

      [dock]
      enabled = true
      background_opacity = 0.5

      [desktop_widgets]
      enabled = true
      schema_version = 2
      widget_order = [ "desktop-widget-0000000000000002" ]

      [desktop_widgets.grid]
      cell_size = 32
      major_interval = 4
      visible = false

      [desktop_widgets.widget.desktop-widget-0000000000000002]
      type = "audio_visualizer"
      output = "DP-1"
      cx = 1274.0
      cy = 1035.0
      box_width = 2496.0
      box_height = 64.0
      placement_width = 2548.0
      placement_height = 1067.0
      rotation = 0.0

      [desktop_widgets.widget.desktop-widget-0000000000000002.settings]
      background = false
      bands = 128
      centered = true
      color_1 = "secondary"
      color_2 = "on_secondary"
      mirrored = true
      reversed = false
      show_wave = false
      show_when_idle = true
    ''
