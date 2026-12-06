use std::env;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::time::Duration;

use serde::Deserialize;
use serde_json::{Value, json};

#[derive(Debug, Deserialize)]
pub struct Window {
    pub id: String,
    pub app_id: String,
    #[allow(dead_code)] // used by `present` in a later change
    pub title: String,
    #[allow(dead_code)] // used by `present` in a later change
    pub focused: bool,
}

#[allow(dead_code)] // used by `present` in a later change
#[derive(Debug, Deserialize)]
pub struct Output {
    pub name: String,
    pub config_name: Option<String>,
}

/// Ask Umbriel for the focused window. `None` means there isn't one.
pub fn focused_window() -> Result<Option<Window>, String> {
    focused_from(request(&json!({ "cmd": "focused-window" }))?)
}

pub fn windows() -> Result<Vec<Window>, String> {
    let value = request(&json!({ "cmd": "windows" }))?;
    serde_json::from_value(value).map_err(|error| format!("windows: {error}"))
}

#[allow(dead_code)] // used by `present` in a later change
pub fn outputs() -> Result<Vec<Output>, String> {
    let value = request(&json!({ "cmd": "outputs" }))?;
    serde_json::from_value(value).map_err(|error| format!("outputs: {error}"))
}

pub fn focus_window(id: &str) -> Result<(), String> {
    request(&json!({
        "cmd": "action",
        "action": "window-focus",
        "window": id,
    }))?;
    Ok(())
}

pub struct Subscription {
    reader: BufReader<UnixStream>,
}

/// Subscribe to `events` (`windows` or `outputs`). The first `next` returns the
/// current state, and every later one a full snapshot that replaces it.
#[allow(dead_code)] // used by `present` in a later change
pub fn subscribe(events: &[&str]) -> Result<Subscription, String> {
    let mut stream = connect()?;
    send(
        &mut stream,
        &json!({ "cmd": "subscribe", "events": events }),
    )?;
    Ok(Subscription {
        reader: BufReader::new(stream),
    })
}

impl Subscription {
    /// Read the next event's `data`. `timeout: None` blocks forever.
    #[allow(dead_code)] // used by `present` in a later change
    pub fn next(&mut self, timeout: Option<Duration>) -> Result<Value, String> {
        self.reader
            .get_ref()
            .set_read_timeout(timeout)
            .map_err(|error| format!("set read timeout: {error}"))?;

        let mut line = String::new();
        match self.reader.read_line(&mut line) {
            Ok(0) => Err("Umbriel closed the connection".to_string()),
            Ok(_) => {
                let event: Value = serde_json::from_str(line.trim())
                    .map_err(|error| format!("invalid event {line:?}: {error}"))?;
                event
                    .get("data")
                    .cloned()
                    .ok_or_else(|| format!("event without data: {line}"))
            }
            Err(error) => Err(format!("read event: {error}")),
        }
    }
}

fn focused_from(value: Value) -> Result<Option<Window>, String> {
    if value.is_null() {
        return Ok(None);
    }
    serde_json::from_value(value)
        .map(Some)
        .map_err(|error| format!("focused-window: {error}"))
}

/// Split a reply line into its `ok` value or its `err` message.
fn parse_reply(line: &str) -> Result<Value, String> {
    let value: Value = serde_json::from_str(line.trim())
        .map_err(|error| format!("invalid reply {line:?}: {error}"))?;

    if let Some(ok) = value.get("ok") {
        return Ok(ok.clone());
    }
    if let Some(message) = value.get("err").and_then(Value::as_str) {
        return Err(message.to_string());
    }
    Err(format!("unexpected reply: {line}"))
}

fn request(request: &Value) -> Result<Value, String> {
    let cmd = request
        .get("cmd")
        .and_then(Value::as_str)
        .unwrap_or("request")
        .to_string();

    let mut stream = connect()?;
    let timeout = Some(Duration::from_secs(1));
    stream
        .set_read_timeout(timeout)
        .map_err(|error| format!("set read timeout: {error}"))?;
    stream
        .set_write_timeout(timeout)
        .map_err(|error| format!("set write timeout: {error}"))?;
    send(&mut stream, request)?;

    let mut reader = BufReader::new(stream);
    let mut reply = String::new();
    reader
        .read_line(&mut reply)
        .map_err(|error| format!("{cmd}: read reply: {error}"))?;
    if reply.is_empty() {
        return Err(format!("{cmd}: Umbriel closed the connection"));
    }

    parse_reply(&reply).map_err(|message| format!("{cmd}: {message}"))
}

fn socket_path() -> Result<PathBuf, String> {
    if let Some(path) = env::var_os("UMBRIEL_SOCKET") {
        return Ok(PathBuf::from(path));
    }

    let runtime_dir = env::var_os("XDG_RUNTIME_DIR")
        .map(PathBuf::from)
        .ok_or_else(|| "XDG_RUNTIME_DIR is not set".to_string())?;
    let display = env::var("WAYLAND_DISPLAY")
        .map_err(|_| "WAYLAND_DISPLAY is not set and UMBRIEL_SOCKET is unset".to_string())?;
    Ok(runtime_dir.join(format!("umbriel-{display}.sock")))
}

fn connect() -> Result<UnixStream, String> {
    let path = socket_path()?;
    UnixStream::connect(&path)
        .map_err(|error| format!("connect to Umbriel at {}: {error}", path.display()))
}

fn send(stream: &mut UnixStream, request: &Value) -> Result<(), String> {
    let mut line = request.to_string();
    line.push('\n');
    stream
        .write_all(line.as_bytes())
        .map_err(|error| format!("write request: {error}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_window_with_extra_fields() {
        let reply = r#"{"ok":{"id":"0x1","app_id":"spotify","title":"Spotify","focused":true,"workspace":3,"floating":false}}"#;
        let value = parse_reply(reply).expect("reply should parse");
        let window: Window = serde_json::from_value(value).expect("window should parse");
        assert_eq!(window.id, "0x1");
        assert_eq!(window.app_id, "spotify");
        assert_eq!(window.title, "Spotify");
        assert!(window.focused);
    }

    #[test]
    fn focused_null_means_none() {
        let value = parse_reply(r#"{"ok":null}"#).expect("reply should parse");
        assert!(focused_from(value).expect("null is valid").is_none());
    }

    #[test]
    fn err_reply_becomes_message() {
        let error = parse_reply(r#"{"err":"unknown window: nope"}"#).expect_err("err is an error");
        assert_eq!(error, "unknown window: nope");
    }

    #[test]
    fn invalid_json_is_an_error_with_the_line() {
        let error = parse_reply("this is not json").expect_err("garbage is an error");
        assert!(error.contains("this is not json"), "got: {error}");
    }
}
