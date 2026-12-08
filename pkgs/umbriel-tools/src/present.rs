use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

use crate::{ipc, lock};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Mode {
    Off,
    Extend,
    Mirror,
}

impl Mode {
    fn as_str(self) -> &'static str {
        match self {
            Mode::Off => "off",
            Mode::Extend => "extend",
            Mode::Mirror => "mirror",
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Cmd {
    Cycle,
    Off,
    Extend,
    Mirror,
    Status,
    Watch,
}

/// What `$XDG_RUNTIME_DIR/present-mode` holds. `mode` is never [`Mode::Off`]
/// there; an absent file means off.
#[derive(Debug)]
struct State {
    mode: Mode,
    output: String,
}

pub fn run(args: &[String]) -> Result<(), String> {
    let cmd = match args.first() {
        Some(arg) => match parse_cmd(arg) {
            Some(cmd) => cmd,
            None => {
                eprintln!("usage: present [cycle|off|extend|mirror|status]");
                std::process::exit(2);
            }
        },
        None => Cmd::Cycle,
    };

    let runtime_dir = std::env::var_os("XDG_RUNTIME_DIR")
        .map(PathBuf::from)
        .ok_or_else(|| "XDG_RUNTIME_DIR is not set".to_string())?;
    let state_path = runtime_dir.join("present-mode");
    let lock_path = runtime_dir.join("present.lock");

    if cmd == Cmd::Watch {
        return watch(&state_path, &lock_path);
    }

    let _lock = lock::lock(&lock_path)?;

    let mut state = match fs::read_to_string(&state_path) {
        Ok(text) => match parse_state(&text) {
            Some(state) => Some(state),
            None => {
                crate::log(format!("cannot parse {}: {text:?}", state_path.display()));
                off(&state_path);
                None
            }
        },
        Err(error) if error.kind() == io::ErrorKind::NotFound => None,
        Err(error) => {
            crate::log(format!("read {}: {error}", state_path.display()));
            None
        }
    };

    if let Some(current) = &state {
        let stale = !is_active("present-mirror.service")
            || match ipc::outputs() {
                Ok(outputs) => !outputs.iter().any(|output| output.name == current.output),
                Err(message) => {
                    crate::log(message);
                    true
                }
            };
        if stale {
            off(&state_path);
            state = None;
        }
    }

    if cmd == Cmd::Status {
        println!(
            "{}",
            state.as_ref().map_or("off", |state| state.mode.as_str())
        );
        return Ok(());
    }

    let current = state.as_ref().map_or(Mode::Off, |state| state.mode);
    let target = next(current, cmd);
    if target == Mode::Off {
        off(&state_path);
        return Ok(());
    }

    let output = if current == Mode::Off {
        external()?
    } else {
        state.map(|state| state.output)
    };
    let Some(output) = output else {
        // No external display: stay off.
        return Ok(());
    };

    enter(&state_path, target, &output)
}

fn parse_cmd(arg: &str) -> Option<Cmd> {
    match arg {
        "cycle" => Some(Cmd::Cycle),
        "off" => Some(Cmd::Off),
        "extend" => Some(Cmd::Extend),
        "mirror" => Some(Cmd::Mirror),
        "status" => Some(Cmd::Status),
        "watch" => Some(Cmd::Watch),
        _ => None,
    }
}

// Off -> extend -> mirror -> off. `status` and `watch` never get here.
fn next(current: Mode, cmd: Cmd) -> Mode {
    match cmd {
        Cmd::Cycle => match current {
            Mode::Off => Mode::Extend,
            Mode::Extend => Mode::Mirror,
            Mode::Mirror => Mode::Off,
        },
        Cmd::Extend => Mode::Extend,
        Cmd::Mirror => Mode::Mirror,
        Cmd::Off => Mode::Off,
        Cmd::Status | Cmd::Watch => current,
    }
}

fn parse_state(text: &str) -> Option<State> {
    let mut parts = text.split_whitespace();
    let mode = match parts.next()? {
        "extend" => Mode::Extend,
        "mirror" => Mode::Mirror,
        _ => return None,
    };
    let output = parts.next()?;
    if parts.next().is_some() {
        return None;
    }
    Some(State {
        mode,
        output: output.to_string(),
    })
}

fn read_state(path: &Path) -> Option<State> {
    let text = fs::read_to_string(path).ok()?;
    match parse_state(&text) {
        Some(state) => Some(state),
        None => {
            crate::log(format!("cannot parse {}: {text:?}", path.display()));
            None
        }
    }
}

/// First external output by name: not eDP-1, and not a virtual output.
fn external() -> Result<Option<String>, String> {
    let outputs = ipc::outputs()?;
    Ok(pick_external(&outputs))
}

fn pick_external(outputs: &[ipc::Output]) -> Option<String> {
    let mut outputs: Vec<&ipc::Output> = outputs.iter().collect();
    outputs.sort_by(|a, b| a.name.cmp(&b.name));
    outputs
        .into_iter()
        .find(|output| output.name != "eDP-1" && output.config_name.is_some())
        .map(|output| output.name.clone())
}

fn off(state_path: &Path) {
    if let Err(message) = run_command(
        crate::SYSTEMCTL,
        &["--user", "stop", "present-mirror.service"],
    ) {
        crate::log(message);
    }

    if state_path.exists() {
        if let Err(error) = fs::remove_file(state_path)
            && error.kind() != io::ErrorKind::NotFound
        {
            crate::log(format!("remove {}: {error}", state_path.display()));
        }
        if let Err(message) = run_command(crate::NOCTALIA, &["msg", "caffeine-disable"]) {
            crate::log(message);
        }
        if let Err(message) = run_command(crate::NOCTALIA, &["msg", "notification-dnd-set", "off"])
        {
            crate::log(message);
        }
    }

    // Last: this can stop the unit `off` is running in.
    if let Err(message) = run_command(
        crate::SYSTEMCTL,
        &["--user", "stop", "--no-block", "present-watch.service"],
    ) {
        crate::log(message);
    }
}

fn enter(state_path: &Path, mode: Mode, output: &str) -> Result<(), String> {
    if !state_path.exists() {
        if let Err(message) = run_command(crate::NOCTALIA, &["msg", "caffeine-enable"]) {
            crate::log(message);
        }
        if let Err(message) = run_command(crate::NOCTALIA, &["msg", "notification-dnd-set", "on"]) {
            crate::log(message);
        }
    }

    fs::write(state_path, format!("{} {output}\n", mode.as_str()))
        .map_err(|error| format!("write {}: {error}", state_path.display()))?;

    match mode {
        Mode::Extend => show_mirror("present-preview", &[output])?,
        // The output is in the title so a window rule can place the window.
        Mode::Mirror => show_mirror(
            &format!("present-mirror {output}"),
            &["--fullscreen-output", output, "eDP-1"],
        )?,
        Mode::Off => {}
    }

    if let Err(message) = run_command(
        crate::SYSTEMCTL,
        &["--user", "start", "present-watch.service"],
    ) {
        crate::log(message);
    }

    Ok(())
}

fn show_mirror(title: &str, args: &[&str]) -> Result<(), String> {
    let previous = match ipc::focused_window() {
        Ok(window) => window.map(|window| window.id),
        Err(message) => {
            crate::log(message);
            None
        }
    };

    // Nothing may be running. `|| true` in the shell version.
    let _ = run_command(
        crate::SYSTEMCTL,
        &["--user", "stop", "present-mirror.service"],
    );

    // Subscribe before starting wl-mirror, so its window can't be missed.
    let mut subscription = ipc::subscribe(&["windows"])?;

    let mut command_args = vec![
        "--user",
        "--quiet",
        "--collect",
        "--unit=present-mirror",
        crate::WL_MIRROR,
        "--title",
        title,
    ];
    command_args.extend_from_slice(args);
    run_command(crate::SYSTEMD_RUN, &command_args)?;

    // wl-mirror gets no frames if it opens without focus.
    let deadline = Instant::now() + Duration::from_secs(3);
    loop {
        let remaining = deadline.saturating_duration_since(Instant::now());
        if remaining.is_zero() {
            crate::log("mirror window did not take focus within 3s");
            break;
        }
        match subscription.next(Some(remaining)) {
            Ok(data) => match serde_json::from_value::<Vec<ipc::Window>>(data) {
                Ok(windows) => {
                    if has_focus(&windows, title) {
                        break;
                    }
                }
                Err(error) => crate::log(format!("windows event: {error}")),
            },
            Err(message) => {
                if Instant::now() < deadline {
                    // The stream broke before the deadline.
                    crate::log(message);
                }
                crate::log("mirror window did not take focus within 3s");
                break;
            }
        }
    }

    if let Some(previous) = previous
        && let Err(message) = ipc::focus_window(&previous)
    {
        crate::log(message);
    }

    Ok(())
}

/// Whether the window titled `title` has keyboard focus.
fn has_focus(windows: &[ipc::Window], title: &str) -> bool {
    windows
        .iter()
        .any(|window| window.active && window.title == title)
}

fn watch(state_path: &Path, lock_path: &Path) -> Result<(), String> {
    let Some(state) = read_state(state_path) else {
        return Ok(());
    };

    let mut subscription = ipc::subscribe(&["outputs"])?;
    loop {
        match subscription.next(None) {
            Ok(data) => {
                let outputs: Vec<ipc::Output> = match serde_json::from_value(data) {
                    Ok(outputs) => outputs,
                    Err(error) => {
                        crate::log(format!("outputs event: {error}"));
                        continue;
                    }
                };
                if outputs.iter().any(|output| output.name == state.output) {
                    continue;
                }

                // The display was unplugged.
                let _lock = lock::lock(lock_path)?;
                off(state_path);
                return Ok(());
            }
            Err(message) => {
                let _lock = lock::lock(lock_path)?;
                off(state_path);
                return Err(message);
            }
        }
    }
}

fn is_active(unit: &str) -> bool {
    Command::new(crate::SYSTEMCTL)
        .args(["--user", "-q", "is-active", unit])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .map(|status| status.success())
        .unwrap_or(false)
}

fn run_command(program: &str, args: &[&str]) -> Result<(), String> {
    let output = Command::new(program)
        .args(args)
        .output()
        .map_err(|error| format!("run {program}: {error}"))?;
    if output.status.success() {
        return Ok(());
    }

    let stderr = String::from_utf8_lossy(&output.stderr);
    let stderr = stderr.trim();
    if stderr.is_empty() {
        Err(format!("{program} exited with {}", output.status))
    } else {
        Err(format!("{program} exited with {}: {stderr}", output.status))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn next_walks_the_table() {
        // current \ cmd: Cycle, Extend, Mirror, Off
        let rows = [
            (
                Mode::Off,
                [Mode::Extend, Mode::Extend, Mode::Mirror, Mode::Off],
            ),
            (
                Mode::Extend,
                [Mode::Mirror, Mode::Extend, Mode::Mirror, Mode::Off],
            ),
            (
                Mode::Mirror,
                [Mode::Off, Mode::Extend, Mode::Mirror, Mode::Off],
            ),
        ];
        for (current, expected) in rows {
            assert_eq!(next(current, Cmd::Cycle), expected[0], "{current:?} cycle");
            assert_eq!(
                next(current, Cmd::Extend),
                expected[1],
                "{current:?} extend"
            );
            assert_eq!(
                next(current, Cmd::Mirror),
                expected[2],
                "{current:?} mirror"
            );
            assert_eq!(next(current, Cmd::Off), expected[3], "{current:?} off");
        }
    }

    #[test]
    fn parses_state() {
        let extend = parse_state("extend DP-1\n").expect("extend should parse");
        assert_eq!(extend.mode, Mode::Extend);
        assert_eq!(extend.output, "DP-1");

        let mirror = parse_state("mirror HDMI-A-1").expect("mirror should parse");
        assert_eq!(mirror.mode, Mode::Mirror);
        assert_eq!(mirror.output, "HDMI-A-1");
    }

    #[test]
    fn rejects_bad_state() {
        assert!(parse_state("off DP-1").is_none());
        assert!(parse_state("").is_none());
        assert!(parse_state("extend").is_none());
        assert!(parse_state("extend DP-1 extra").is_none());
    }

    #[test]
    fn picks_first_external_output_by_name() {
        let outputs = vec![
            ipc::Output {
                name: "eDP-1".to_string(),
                config_name: Some("eDP-1".to_string()),
            },
            ipc::Output {
                name: "DP-2".to_string(),
                config_name: Some("DP-2".to_string()),
            },
            ipc::Output {
                name: "DP-1".to_string(),
                config_name: Some("DP-1".to_string()),
            },
            ipc::Output {
                name: "HEADLESS-1".to_string(),
                config_name: None,
            },
        ];
        assert_eq!(pick_external(&outputs), Some("DP-1".to_string()));
    }

    fn window(title: &str, focused: bool, active: bool) -> ipc::Window {
        serde_json::from_value(serde_json::json!({
            "id": "0x1",
            "app_id": "at.yrlf.wl_mirror",
            "title": title,
            "focused": focused,
            "active": active,
        }))
        .expect("window should parse")
    }

    #[test]
    fn mirror_needs_keyboard_focus() {
        // Focused on its own workspace (the external output) but not active.
        let windows = [window("present-mirror DP-1", true, false)];
        assert!(!has_focus(&windows, "present-mirror DP-1"));

        let windows = [window("present-mirror DP-1", true, true)];
        assert!(has_focus(&windows, "present-mirror DP-1"));

        let windows = [window("other", true, true)];
        assert!(!has_focus(&windows, "present-mirror DP-1"));
    }

    #[test]
    fn no_external_output() {
        let outputs = vec![ipc::Output {
            name: "eDP-1".to_string(),
            config_name: Some("eDP-1".to_string()),
        }];
        assert_eq!(pick_external(&outputs), None);
    }
}
