{
  pkgs,
  ...
}:
let
  toml = pkgs.formats.toml { };
in
{
  home.packages = [ pkgs.herdr ];

  # Home Manager owns config.toml, so it's read-only. Changes made in herdr's
  # settings screen can't be saved; set them here instead.
  xdg.configFile."herdr/config.toml".source = toml.generate "herdr-config.toml" {
    # Skip the first-run setup. It tries to write to this file.
    onboarding = false;

    # Follow foot's Catppuccin Macchiato palette.
    theme.name = "terminal";

    terminal.default_shell = "fish";

    # Nix updates herdr, so don't check herdr.dev for new versions.
    # Agent detection updates are still fetched.
    update.version_check = false;

    keys = {
      # Same direction keys as Umbriel: Y, H, A, E for left, down, up, right.
      focus_pane_left = "prefix+y";
      focus_pane_down = "prefix+h";
      focus_pane_up = "prefix+a";
      focus_pane_right = "prefix+e";
      navigate_pane_left = "y";
      navigate_pane_down = "h";
      navigate_pane_up = "a";
      navigate_pane_right = "e";
      # prefix+e is taken by focus_pane_right above.
      edit_scrollback = "prefix+shift+e";

      switch_workspace = "prefix+shift+1..9";
      focus_agent = "prefix+alt+1..9";
      next_agent = "prefix+period";
      previous_agent = "prefix+comma";

      command = [
        {
          key = "prefix+t";
          type = "popup";
          command = "exec fish";
          description = "scratch terminal";
          width = "80%";
          height = "80%";
        }
      ];
    };

    ui = {
      # Put agents that need attention at the top of the sidebar.
      agent_panel_sort = "priority";
      status_indicators = "symbols";
      tab_bar_right = [
        { type = "zoom"; }
        { type = "hostname"; }
      ];
      tab_bar_right_separator = " · ";

      # Agents finishing or waiting for input show up as Noctalia notifications.
      toast.delivery = "system";
    };
  };
}
