use std::fs::{File, OpenOptions};
use std::path::Path;

/// Take an exclusive lock on `path`, blocking until it is available.
///
/// The lock is released when the returned [`File`] is dropped. std opens files
/// close-on-exec, so an `exec` releases it too.
pub fn lock(path: &Path) -> Result<File, String> {
    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .truncate(false)
        .open(path)
        .map_err(|error| format!("open {}: {error}", path.display()))?;
    file.lock()
        .map_err(|error| format!("lock {}: {error}", path.display()))?;
    Ok(file)
}
