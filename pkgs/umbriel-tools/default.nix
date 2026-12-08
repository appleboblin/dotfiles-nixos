{
  lib,
  rustPlatform,
  systemd,
  wl-mirror,
  noctalia,
}:
rustPlatform.buildRustPackage {
  pname = "umbriel-tools";
  version = "0.1.0";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Cargo.toml
      ./Cargo.lock
      ./src
    ];
  };

  cargoLock.lockFile = ./Cargo.lock;

  # Absolute paths baked in at compile time (read with option_env!), so the
  # binary needs no wrapper script and no PATH from its caller.
  env = {
    UMBRIEL_TOOLS_SYSTEMCTL = "${systemd}/bin/systemctl";
    UMBRIEL_TOOLS_SYSTEMD_RUN = "${systemd}/bin/systemd-run";
    UMBRIEL_TOOLS_WL_MIRROR = "${wl-mirror}/bin/wl-mirror";
    UMBRIEL_TOOLS_NOCTALIA = lib.getExe' noctalia "noctalia";
  };

  # One binary, called by several names (see src/main.rs)
  postInstall = ''
    ln -s umbriel-tools $out/bin/umbriel-toggle-app
    ln -s umbriel-tools $out/bin/present
  '';

  meta.mainProgram = "umbriel-tools";
}
