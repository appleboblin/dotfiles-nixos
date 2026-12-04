{
  config,
  ctp,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    inputs.noctalia.homeModules.default
  ];
  home.packages = with pkgs; [
    ddcutil
  ];
  programs.noctalia = {
    enable = true;

    settings = {
      battery.warning_threshold = 25;

      brightness.enable_ddcutil = true;

      control_center.shortcuts = [
        { type = "bluetooth"; }
        { type = "caffeine"; }
        { type = "nightlight"; }
        { type = "notification"; }
        { type = "power_profile"; }
        { type = "keyboard_layout"; }
      ];

      idle = {
        behavior_order = lib.mkDefault [
          "lock"
          "screen-off"
          "lock-and-suspend"
        ];
        pre_action_fade_seconds = 0;
        behavior = {
          lock = {
            action = "lock";
            enabled = true;
          };
          "screen-off" = {
            action = "screen_off";
            enabled = true;
          };
          "lock-and-suspend".enabled = true;
        };
      };

      location.auto_locate = true;

      lockscreen = {
        blur_intensity = 0.099999997764825821;
        tint_intensity = 0.0;
        transition = [ ];
      };

      lockscreen_widgets = {
        enabled = true;
        schema_version = 2;
        grid = {
          major_interval = 4;
          visible = true;
        };
      };

      nightlight.enabled = true;

      osd.kinds = {
        media = false;
      };

      shell = {
        avatar_path = "${./jigglypuff.png}";
        font_family = "Inter Nerd Font";
        polkit_agent = true;
        screen_time_enabled = true;
        animation.enabled = false;
        popup_shadows = false;
        launcher = {
          categories = false;
          compact = true;
          layout = "simple";
          show_app_actions = true;
          providers = {
            session.global = true;
            windows.global = true;
          };
        };
        panel = {
          open_near_click_control_center = true;
          open_near_click_session = true;
          shadow = false;
        };
        screenshot = {
          directory = "${config.xdg.userDirs.extraConfig.SCREENSHOT}";
          filename_pattern = "screenshot_%Y%m%d_%H%M%S";
          annotate = true;
          confirm_region = true;
          remember_last_region = true;
          skip_annotate_on_copy_save = true;
        };
      };

      theme = {
        builtin = "Catppuccin";
        community_palette = "Catppuccin ${ctp.Flavor} ${ctp.Accent}";
        mode = "dark";
        source = "community";
        wallpaper_scheme = "m3-content";
        templates = {
          enable_builtin_templates = true;
          builtin_ids = [ "luciole" ];
          enable_community_templates = false;
        };
      };

      wallpaper = {
        default.path = "${./WP_Laser_Up-2560x1440_00229.jpg}";
      };

      widget = {
        clock.format = "{:%a %d %b %H:%M}";
        media.hide_when_no_media = true;
        network.show_label = false;
        tray.drawer = true;
        workspaces = {
          active_pill_size = 1.0;
          show_labels = false;
          hide_when_empty = true;
          max_label_chars = 1;
          focused_output_only = true;
        };
      };
    };
  };
}
