use std::fs;
use std::io;
use std::path::{Path, PathBuf};

use crate::{ipc, lock};

pub fn run(args: &[String]) -> Result<(), String> {
    if args.is_empty() {
        eprintln!("usage: umbriel-toggle-app <app-id> [command…]");
        std::process::exit(2);
    }

    let app_id = args[0].as_str();
    let command = &args[1..];

    let runtime_dir = std::env::var_os("XDG_RUNTIME_DIR")
        .map(PathBuf::from)
        .ok_or_else(|| "XDG_RUNTIME_DIR is not set".to_string())?;
    let state = runtime_dir.join(format!("umbriel-toggle-app-{app_id}"));
    let lock_path = runtime_dir.join(format!("umbriel-toggle-app-{app_id}.lock"));
    let _lock = lock::lock(&lock_path)?;

    match ipc::focused_window() {
        Ok(Some(window)) if window.app_id == app_id => {
            jump_back(&state);
            return Ok(());
        }
        Ok(focused) => remember(&state, focused.as_ref())?,
        // Without a focused window we can still switch, but we must not
        // overwrite the state we would jump back to.
        Err(message) => crate::log(message),
    }

    switch_to(app_id, command)
}

fn jump_back(state: &Path) {
    if let Some(previous) = read_state(state)
        && let Err(message) = ipc::focus_window(&previous)
    {
        // The window we came from may be gone.
        crate::log(message);
    }
}

fn remember(state: &Path, focused: Option<&ipc::Window>) -> Result<(), String> {
    match focused {
        Some(window) => fs::write(state, format!("{}\n", window.id))
            .map_err(|error| format!("write {}: {error}", state.display())),
        None => match fs::remove_file(state) {
            Ok(()) => Ok(()),
            Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
            Err(error) => Err(format!("remove {}: {error}", state.display())),
        },
    }
}

fn read_state(state: &Path) -> Option<String> {
    let contents = fs::read_to_string(state).ok()?;
    let id = contents.trim();
    (!id.is_empty()).then(|| id.to_string())
}

fn switch_to(app_id: &str, command: &[String]) -> Result<(), String> {
    let windows = ipc::windows()?;
    if let Some(window) = windows.into_iter().find(|window| window.app_id == app_id) {
        return ipc::focus_window(&window.id);
    }

    if command.is_empty() {
        return Err(format!("no window for {app_id} and no command to start it"));
    }

    use std::os::unix::process::CommandExt;
    let error = std::process::Command::new(&command[0])
        .args(&command[1..])
        .exec();
    Err(format!("exec {}: {error}", command.join(" ")))
}
