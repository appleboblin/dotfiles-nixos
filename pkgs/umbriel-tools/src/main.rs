mod ipc;
mod lock;
mod toggle;

use std::path::Path;
use std::process::ExitCode;

// Absolute paths baked in at compile time by pkgs/umbriel-tools/default.nix.
// The fallbacks are for `cargo test` and `cargo run` outside Nix.
#[allow(dead_code)] // used by `present` in a later change
pub const SYSTEMCTL: &str = match option_env!("UMBRIEL_TOOLS_SYSTEMCTL") {
    Some(path) => path,
    None => "systemctl",
};
#[allow(dead_code)] // used by `present` in a later change
pub const SYSTEMD_RUN: &str = match option_env!("UMBRIEL_TOOLS_SYSTEMD_RUN") {
    Some(path) => path,
    None => "systemd-run",
};
#[allow(dead_code)] // used by `present` in a later change
pub const WL_MIRROR: &str = match option_env!("UMBRIEL_TOOLS_WL_MIRROR") {
    Some(path) => path,
    None => "wl-mirror",
};
#[allow(dead_code)] // used by `present` in a later change
pub const NOCTALIA: &str = match option_env!("UMBRIEL_TOOLS_NOCTALIA") {
    Some(path) => path,
    None => "noctalia",
};

const USAGE: &str = "usage: umbriel-tools <toggle-app|present> …";

/// Print an error the same way `main` prints a failed command.
pub fn log(message: impl std::fmt::Display) {
    eprintln!("umbriel-tools: {message}");
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().collect();
    if args.is_empty() {
        eprintln!("{USAGE}");
        return ExitCode::from(2);
    }

    let program = Path::new(&args[0])
        .file_name()
        .map(|name| name.to_string_lossy().into_owned())
        .unwrap_or_default();

    let result = match program.as_str() {
        "umbriel-toggle-app" => toggle::run(&args[1..]),
        _ => match args.get(1).map(String::as_str) {
            Some("toggle-app") => toggle::run(&args[2..]),
            _ => {
                eprintln!("{USAGE}");
                return ExitCode::from(2);
            }
        },
    };

    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            log(message);
            ExitCode::FAILURE
        }
    }
}
