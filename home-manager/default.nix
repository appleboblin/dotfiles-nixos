{
  config,
  inputs,
  pkgs,
  user,
  ...
}:
let
  # Claude Code updates faster than nixos-unstable, so take it from master
  pkgsMaster = import inputs.nixpkgs-master {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfreePredicate = pkg: pkgs.lib.getName pkg == "claude-code";
  };
in
{
  imports = [
    ./graphical
    ./programs
    ./shell
    ./themes
  ];

  home = {
    username = user;
    homeDirectory = "/home/${user}";

    # Don't Delete!
    stateVersion = "23.11";

    packages = with pkgs; [
      chromium
      distrobox
      pavucontrol
      libreoffice
      vlc
      file-roller
      ristretto

      # Provides org.gnome.keyring.SystemPrompter
      gcr_4

      # Other
      vesktop
      fluxer-bin
      filezilla
      inkscape
      remmina
      gimp
      kdePackages.okular
      element-desktop
      v4l-utils
      file
      pcloud
      calibre
      libation
      obsidian
      proton-pass
      cryptomator
      proton-vpn
      seahorse
      tinymist
      prettypst
      winbox
      wakeonlan
      pkgsMaster.claude-code
      opencode
      bun
      (symlinkJoin {
        name = "orca-slicer";
        paths = [ orca-slicer ];
        nativeBuildInputs = [ makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/orca-slicer \
            --set WEBKIT_DISABLE_DMABUF_RENDERER 1 \
             --set WEBKIT_DISABLE_COMPOSITING_MODE 1 \
             --prefix PATH : ${lib.makeBinPath [ python3 ]}
        '';
      })
    ];

    sessionVariables = {
      EDITOR = "zeditor -w";
      BROWSER = "vivaldi";
    };
  };

  # default stuff
  xdg = {
    configFile."mimeapps.list".force = true;
    mimeApps = {
      enable = true;
      defaultApplications = {
        # desktop files from environment.systemPackages are located in
        # /run/current-system/sw/share/applications/
        # desktof files from home-manager are located in
        # /etc/profiles/per-user/appleboblin/share/applications
        # /nix/store/hash-home-manager-path/share/applications
        # MIME types https://www.sitepoint.com/mime-types-complete-list/
        # browser stuff
        "default-web-browser" = [ "vivaldi-stable.desktop" ];
        "x-scheme-handler/http" = [ "vivaldi-stable.desktop" ];
        "x-scheme-handler/https" = [ "vivaldi-stable.desktop" ];
        "x-scheme-handler/about" = [ "vivaldi-stable.desktop" ];
        "x-scheme-handler/unknown" = [ "vivaldi-stable.desktop" ];
        "text/html" = [ "vivaldi-stable.desktop" ];

        # text editor
        "text/plain" = "dev.zed.Zed.desktop";
        "text/css" = "dev.zed.Zed.desktop";
        "text/javascript" = "dev.zed.Zed.desktop";
        "text/markdown" = "dev.zed.Zed.desktop";
        "text/xml" = "dev.zed.Zed.desktop";
        "text/csv" = "dev.zed.Zed.desktop";
        "text/rtf" = "dev.zed.Zed.desktop";
        "text/vtt" = "dev.zed.Zed.desktop";
        "text/x-c" = "dev.zed.Zed.desktop";
        "text/x-c++" = "dev.zed.Zed.desktop";
        "text/x-java" = "dev.zed.Zed.desktop";
        "text/x-python" = "dev.zed.Zed.desktop";
        "text/x-php" = "dev.zed.Zed.desktop";
        "text/x-shellscript" = "dev.zed.Zed.desktop";
        "text/x-sql" = "dev.zed.Zed.desktop";
        "text/x-yaml" = "dev.zed.Zed.desktop";
        "text/x-lua" = "dev.zed.Zed.desktop";
        "text/x-perl" = "dev.zed.Zed.desktop";
        "text/x-ruby" = "dev.zed.Zed.desktop";
        "application/rtf" = "dev.zed.Zed.desktop";

        "application/pdf" = [ "okularApplication_pdf.desktop" ];
        # word documents open with libreoffice writer
        "application/msword" = [ "writer.desktop" ]; # .doc
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document" = [ "writer.desktop" ]; # .docx
        "application/vnd.oasis.opendocument.text" = [ "writer.desktop" ]; # .odt

        "image/jpeg" = [ "org.xfce.ristretto.desktop" ];
        "image/png" = [ "org.xfce.ristretto.desktop" ];
      };
    };
    userDirs = {
      enable = true;
      createDirectories = true;
      setSessionVariables = false;
      extraConfig = {
        GITHUB = "${config.home.homeDirectory}/github";
        SCREENSHOT = "${config.home.homeDirectory}/Pictures/Screenshots";
        SHARE = "${config.home.homeDirectory}/Share";
      };
    };
  };

  programs = {
    # Let Home Manager install and manage itself.
    home-manager.enable = true;

    # github
    git = {
      enable = true;
      signing.format = null;
      includes = [
        {
          # personal
          condition = "gitdir:~/";
          contents.user = {
            email = "github@appleboblin.com";
            name = user;
          };
        }
      ];
      ignores = [ ".direnv/" ];
    };
  };
}
