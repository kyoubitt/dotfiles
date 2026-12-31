//! Copying and moving without ever losing a file. A copy is made under a hidden name beside its
//! destination and gets its real name only once it is whole. A move to another drive removes the
//! original last, after the copy was written out and compared. No rename here overwrites anything.
use std::ffi::CString;
use std::fs::{self, File, Metadata};
use std::io::{self, Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};

use super::engine::Shared;
use super::file_item::format_bytes;
use super::ops::{keep_mode, unique_path};
use crate::i18n::trf;

/// Bytes copied between two checks for pause and cancel.
const CHUNK: usize = 1 << 20;

fn name_of(path: &Path) -> String {
    path.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_else(|| path.display().to_string())
}

fn exists(path: &Path) -> bool {
    path.symlink_metadata().is_ok()
}

fn c_path(path: &Path) -> io::Result<CString> {
    CString::new(path.as_os_str().as_bytes()).map_err(|_| io::ErrorKind::InvalidInput.into())
}

/// Rename that fails with `AlreadyExists` instead of overwriting.
pub fn rename_new(from: &Path, to: &Path) -> io::Result<()> {
    let (a, b) = (c_path(from)?, c_path(to)?);
    // SAFETY: two NUL-terminated paths that outlive the call
    if unsafe { libc::renameat2(libc::AT_FDCWD, a.as_ptr(), libc::AT_FDCWD, b.as_ptr(), libc::RENAME_NOREPLACE) } == 0 {
        return Ok(());
    }
    let err = io::Error::last_os_error();
    match err.raw_os_error() {
        // The file system can't promise it (some network and FUSE drives): look first, then rename
        Some(libc::EINVAL | libc::ENOSYS | libc::EOPNOTSUPP) => {
            if exists(to) { Err(io::ErrorKind::AlreadyExists.into()) } else { fs::rename(from, to) }
        }
        _ => Err(err),
    }
}

/// Renames `(from, to)` pairs together, through temporary names so that names can be swapped.
/// Returns the pairs that were renamed and the first error.
pub fn rename_all(pairs: &[(PathBuf, PathBuf)]) -> (Vec<(PathBuf, PathBuf)>, Option<io::Error>) {
    // Back to the old name; if that was taken meanwhile, next to it, never over it or left hidden
    let put_back = |temp: &Path, old: &Path| {
        if rename_new(temp, old).is_err()
            && let (Some(dir), Some(name)) = (old.parent(), old.file_name())
        {
            let _ = rename_new(temp, &unique_path(dir, name, "copy"));
        }
    };
    let mut staged: Vec<(&PathBuf, PathBuf, &PathBuf)> = Vec::new();
    for (from, to) in pairs {
        let temp = from.with_file_name(hidden_name("rename"));
        if let Err(err) = rename_new(from, &temp) {
            for (old, temp, _) in staged.into_iter().rev() {
                put_back(&temp, old);
            }
            return (Vec::new(), Some(err));
        }
        staged.push((from, temp, to));
    }
    let (mut done, mut failed, mut failure) = (Vec::new(), Vec::new(), None);
    for (from, temp, to) in staged {
        match rename_new(&temp, to) {
            Ok(()) => done.push((from.clone(), to.clone())),
            Err(err) => {
                failed.push((from, temp));
                failure.get_or_insert(err);
            }
        }
    }
    // Only now is it known which of the old names are free again
    for (from, temp) in failed {
        put_back(&temp, from);
    }
    (done, failure)
}


fn hidden_name(what: &str) -> String {
    static NEXT: AtomicU64 = AtomicU64::new(0);
    format!(".eclipse-{what}-{}-{}", std::process::id(), NEXT.fetch_add(1, Relaxed))
}

/// An unfinished copy. Whatever is still under its hidden name when this is dropped is removed.
struct Part(PathBuf);

impl Drop for Part {
    fn drop(&mut self) {
        // Folders copied from read-only ones can't be emptied until they may be written to
        fn open_up(path: &Path) {
            if path.symlink_metadata().is_ok_and(|m| m.is_dir()) {
                let _ = fs::set_permissions(path, fs::Permissions::from_mode(0o700));
                for entry in fs::read_dir(path).into_iter().flatten().flatten() {
                    open_up(&entry.path());
                }
            }
        }
        if exists(&self.0) {
            open_up(&self.0);
            let _ = super::ops::remove_tree(&self.0);
        }
    }
}

/// One thing that was copied, and what the original was like before.
struct Copied {
    from: PathBuf,
    to: PathBuf,
    was: Metadata,
}

struct Copying<'a> {
    shared: &'a Shared,
    moving: bool,
    copied: Vec<Copied>,
    left_out: usize,
}

/// What `put` did.
pub struct Put {
    /// Where it is now.
    pub at: PathBuf,
    /// Sockets and devices inside a copied folder, which can't be copied.
    pub left_out: usize,
    /// The copy is whole and in place, but the original could not be removed (all of it).
    pub kept: Option<io::Error>,
}

/// Copies `src` to `target`, and removes the original afterwards when `moving`. `place` gives the
/// finished copy its name: it renames its first argument to `target` and returns the name it got.
pub fn put(shared: &Shared, src: &Path, target: &Path, moving: bool, place: impl FnOnce(&Path) -> io::Result<PathBuf>) -> io::Result<Put> {
    let into = target.parent().ok_or(io::ErrorKind::InvalidInput)?;
    let meta = src.symlink_metadata()?;
    if !(meta.is_dir() || meta.is_file() || meta.is_symlink()) {
        return Err(special(src));
    }
    if moving && let Some(parent) = src.parent() {
        // Better to say so now than after copying everything
        may_change(parent)?;
    }
    if fs::metadata(into)?.dev() != meta.dev() {
        check_room(src, into)?;
    }
    let part = Part(into.join(hidden_name("part")));
    let mut job = Copying { shared, moving, copied: Vec::new(), left_out: 0 };
    job.tree(src, &part.0)?;
    if moving {
        // Everything is on the drive before it is read back, not just in memory
        let dir = File::open(into)?;
        // SAFETY: an open descriptor
        if unsafe { libc::syncfs(dir.as_raw_fd()) } != 0 {
            return Err(io::Error::last_os_error());
        }
        for copied in &job.copied {
            compare(shared, copied)?;
        }
        shared.checkpoint()?;
    }
    let at = place(&part.0)?;
    let kept = if moving { remove_originals(&job.copied).err() } else { None };
    Ok(Put { at, left_out: job.left_out, kept })
}

fn special(path: &Path) -> io::Error {
    io::Error::other(trf("“{}” is a socket or a device, not a file", &[&name_of(path)]))
}

fn may_change(folder: &Path) -> io::Result<()> {
    let path = c_path(folder)?;
    // SAFETY: a NUL-terminated path that outlives the call
    if unsafe { libc::access(path.as_ptr(), libc::W_OK) } == 0 { Ok(()) } else { Err(io::Error::last_os_error()) }
}

fn check_room(src: &Path, into: &Path) -> io::Result<()> {
    let path = c_path(into)?;
    let mut space = std::mem::MaybeUninit::<libc::statvfs>::zeroed();
    // SAFETY: a NUL-terminated path and room for the answer, which starts out as valid zeroes
    let space = unsafe {
        if libc::statvfs(path.as_ptr(), space.as_mut_ptr()) != 0 {
            return Ok(());
        }
        space.assume_init()
    };
    // Some network drives don't know their size
    if space.f_blocks == 0 {
        return Ok(());
    }
    let (mut files, mut needed) = (0, 0);
    super::engine::measure(src, &mut files, &mut needed);
    let free = space.f_bavail as u64 * space.f_frsize as u64;
    if needed > free { Err(io::Error::other(trf("Not enough room: {} needed, {} free", &[&format_bytes(needed), &format_bytes(free)]))) } else { Ok(()) }
}

impl Copying<'_> {
    fn tree(&mut self, src: &Path, dst: &Path) -> io::Result<()> {
        self.shared.checkpoint()?;
        let meta = src.symlink_metadata()?;
        if meta.is_symlink() {
            std::os::unix::fs::symlink(fs::read_link(src)?, dst)?;
        } else if meta.is_dir() {
            fs::create_dir(dst)?;
            for entry in fs::read_dir(src)? {
                let entry = entry?;
                self.tree(&entry.path(), &dst.join(entry.file_name()))?;
            }
            super::xattr::copy_user(src, dst);
            if let (Ok(modified), Ok(folder)) = (meta.modified(), File::open(dst)) {
                let _ = folder.set_modified(modified);
            }
            // Last, or a read-only folder couldn't be filled
            keep_mode(fs::set_permissions(dst, meta.permissions()))?;
        } else if meta.is_file() {
            self.shared.set_current(&name_of(src));
            copy_file(self.shared, src, dst)?;
        } else if self.moving {
            return Err(special(src));
        } else {
            self.left_out += 1;
            return Ok(());
        }
        if !meta.is_dir() {
            self.shared.files_done.fetch_add(1, Relaxed);
        }
        if self.moving {
            self.copied.push(Copied { from: src.to_path_buf(), to: dst.to_path_buf(), was: meta });
        }
        Ok(())
    }
}

/// Up to `CHUNK` bytes from `reader` to `writer` inside the kernel, at both files' positions. The data
/// never passes through Eclipse, and file systems that can (btrfs, XFS, NFS) share the blocks instead of copying them.
fn copy_range(reader: &File, writer: &File) -> io::Result<usize> {
    // SAFETY: two open descriptors; null offsets make the kernel use and advance the files' own positions
    let n = unsafe { libc::copy_file_range(reader.as_raw_fd(), std::ptr::null_mut(), writer.as_raw_fd(), std::ptr::null_mut(), CHUNK, 0) };
    if n < 0 { Err(io::Error::last_os_error()) } else { Ok(n as usize) }
}

fn copy_file(shared: &Shared, src: &Path, dst: &Path) -> io::Result<()> {
    let mut reader = File::open(src)?;
    let meta = reader.metadata()?;
    let mut writer = fs::OpenOptions::new().write(true).create_new(true).open(dst)?;
    let mut in_kernel = true;
    let mut buffer = Vec::new();
    let mut copied = 0u64;
    loop {
        shared.checkpoint()?;
        let step = if in_kernel {
            match copy_range(&reader, &writer) {
                // Files such as those in /proc claim to be empty to the kernel copy; read them the plain way
                Ok(0) if copied == 0 => {
                    in_kernel = false;
                    continue;
                }
                // Not supported between these files: copy through a buffer instead
                Err(e) if matches!(e.raw_os_error(), Some(libc::EXDEV | libc::ENOSYS | libc::EINVAL | libc::EOPNOTSUPP | libc::EPERM | libc::EBADF)) => {
                    in_kernel = false;
                    continue;
                }
                other => other,
            }
        } else {
            buffer.resize(CHUNK, 0);
            reader.read(&mut buffer).and_then(|n| writer.write_all(&buffer[..n]).map(|()| n))
        };
        let n = match step {
            Ok(n) => n,
            // A signal, not a cancelled job
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(e),
        };
        if n == 0 {
            break;
        }
        copied += n as u64;
        shared.bytes_done.fetch_add(n as u64, Relaxed);
    }
    // Tags, comments and ratings live in extended attributes; set them while the copy is still writable
    super::xattr::copy_user(src, dst);
    keep_mode(writer.set_permissions(meta.permissions()))?;
    if let Ok(modified) = meta.modified() {
        let _ = writer.set_modified(modified);
    }
    Ok(())
}

/// Reads the copy back and holds it against the original.
fn compare(shared: &Shared, c: &Copied) -> io::Result<()> {
    let differs = || io::Error::other(trf("The copy of “{}” didn't match, so the original was kept", &[&name_of(&c.from)]));
    if c.was.is_symlink() {
        return if fs::read_link(&c.from)? == fs::read_link(&c.to)? { Ok(()) } else { Err(differs()) };
    }
    if !c.was.is_file() {
        return Ok(());
    }
    shared.set_current(&trf("Checking {}", &[&name_of(&c.from)]));
    let mut a = File::open(&c.from)?;
    // A copy of a file nobody may read, such as mode 200, can't be read back; the size has to do
    let mut b = match File::open(&c.to) {
        Err(e) if e.kind() == io::ErrorKind::PermissionDenied && c.to.metadata()?.len() == c.was.len() => return Ok(()),
        other => other?,
    };
    // SAFETY: an open descriptor. Read what arrived on the drive, not what is still in memory
    unsafe { libc::posix_fadvise(b.as_raw_fd(), 0, 0, libc::POSIX_FADV_DONTNEED) };
    let (mut x, mut y) = (vec![0; CHUNK], vec![0; CHUNK]);
    loop {
        shared.checkpoint()?;
        let n = match a.read(&mut x) {
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            other => other?,
        };
        if n == 0 {
            return if b.read(&mut y[..1])? == 0 { Ok(()) } else { Err(differs()) };
        }
        match b.read_exact(&mut y[..n]) {
            Err(e) if e.kind() != io::ErrorKind::UnexpectedEof => return Err(e),
            Ok(()) if x[..n] == y[..n] => {}
            _ => return Err(differs()),
        }
        shared.bytes_done.fetch_add(n as u64, Relaxed);
    }
}

/// Deletes exactly what was copied. What was added or changed since then stays, and so does its folder.
fn remove_originals(copied: &[Copied]) -> io::Result<()> {
    let mut first = Ok(());
    // Folders come after what is in them
    for c in copied {
        let gone = match c.from.symlink_metadata() {
            Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(()),
            Err(e) => Err(e),
            Ok(_) if c.was.is_dir() => fs::remove_dir(&c.from),
            Ok(now) if (now.dev(), now.ino(), now.len(), now.mtime(), now.mtime_nsec()) != (c.was.dev(), c.was.ino(), c.was.len(), c.was.mtime(), c.was.mtime_nsec()) => {
                Err(io::Error::other(trf("“{}” changed while it was being moved", &[&name_of(&c.from)])))
            }
            Ok(_) => fs::remove_file(&c.from),
        };
        first = first.and(gone);
    }
    first
}

/// Move `src` to the exact path `dst`, copying to another drive when it has to. Never overwrites.
pub fn move_path(src: &Path, dst: &Path) -> io::Result<()> {
    match rename_new(src, dst) {
        Err(e) if e.raw_os_error() == Some(libc::EXDEV) => {}
        other => return other,
    }
    let put = put(&Shared::default(), src, dst, true, |part| rename_new(part, dst).map(|()| dst.to_path_buf()))?;
    put.kept.map_or(Ok(()), |e| Err(still_there(&e)))
}

pub fn still_there(why: &io::Error) -> io::Error {
    io::Error::other(trf("Copied, but the original is still there: {}", &[why]))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sandbox(root: &Path, name: &str) -> PathBuf {
        let dir = root.join(format!("eclipse_safe_{name}_{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    /// Folders on two different drives, or `None` where /dev/shm is not one.
    fn two_drives(name: &str) -> Option<(PathBuf, PathBuf)> {
        let shm = Path::new("/dev/shm");
        if !shm.is_dir() || shm.metadata().unwrap().dev() == std::env::temp_dir().metadata().unwrap().dev() {
            return None;
        }
        Some((sandbox(&std::env::temp_dir(), name), sandbox(shm, name)))
    }

    fn names(dir: &Path) -> Vec<String> {
        let mut names: Vec<_> = fs::read_dir(dir).unwrap().map(|e| e.unwrap().file_name().to_string_lossy().into_owned()).collect();
        names.sort();
        names
    }

    fn fifo(path: &Path) {
        // SAFETY: a NUL-terminated path
        assert_eq!(unsafe { libc::mkfifo(c_path(path).unwrap().as_ptr(), 0o600) }, 0);
    }

    fn clean(dirs: &[&Path]) {
        for dir in dirs {
            drop(Part(dir.to_path_buf()));
        }
    }

    #[test]
    fn a_rename_never_overwrites() {
        let dir = sandbox(&std::env::temp_dir(), "rename");
        fs::write(dir.join("a"), "A").unwrap();
        fs::write(dir.join("b"), "B").unwrap();
        assert_eq!(rename_new(&dir.join("a"), &dir.join("b")).unwrap_err().kind(), io::ErrorKind::AlreadyExists);
        assert_eq!(fs::read_to_string(dir.join("b")).unwrap(), "B");

        // a and c trade places, while b can't take a name that is in use: it keeps its own
        fs::write(dir.join("c"), "C").unwrap();
        fs::write(dir.join("taken"), "T").unwrap();
        let p = |n: &str| dir.join(n);
        let (done, error) = rename_all(&[(p("a"), p("c")), (p("b"), p("taken")), (p("c"), p("a"))]);
        assert_eq!(done.len(), 2);
        assert_eq!(error.unwrap().kind(), io::ErrorKind::AlreadyExists);
        assert_eq!(["a", "b", "c", "taken"].map(|n| fs::read_to_string(p(n)).unwrap()), ["C", "B", "A", "T"]);

        // b gets a's old name while a can't be renamed: a ends up beside it, not over it and not hidden
        let (done, error) = rename_all(&[(p("a"), p("taken")), (p("b"), p("a"))]);
        assert!(done.len() == 1 && error.is_some());
        assert_eq!(fs::read_to_string(p("a")).unwrap(), "B");
        assert_eq!(fs::read_to_string(p("a (copy)")).unwrap(), "C");
        assert_eq!(names(&dir), ["a", "a (copy)", "c", "taken"]);
        clean(&[&dir]);
    }

    #[test]
    fn a_move_to_another_drive_keeps_everything() {
        let Some((here, there)) = two_drives("move") else { return };
        let odd = std::ffi::OsStr::from_bytes(b"odd \xff\n name");
        let album = here.join("album");
        fs::create_dir_all(album.join("locked")).unwrap();
        fs::write(album.join(odd), vec![9u8; 2_500_000]).unwrap();
        fs::write(album.join("locked/inside"), "x").unwrap();
        fs::write(album.join("empty"), "").unwrap();
        std::os::unix::fs::symlink("nowhere", album.join("broken")).unwrap();
        fs::set_permissions(album.join(odd), fs::Permissions::from_mode(0o640)).unwrap();
        let modified = album.join(odd).metadata().unwrap().modified().unwrap();

        move_path(&album, &there.join("album")).unwrap();
        assert!(!album.exists());
        let moved = there.join("album");
        assert_eq!(fs::read(moved.join(odd)).unwrap(), vec![9u8; 2_500_000]);
        let meta = moved.join(odd).metadata().unwrap();
        assert_eq!((meta.permissions().mode() & 0o777, meta.modified().unwrap()), (0o640, modified));
        assert_eq!(fs::read_link(moved.join("broken")).unwrap(), Path::new("nowhere"));
        assert_eq!(fs::read_to_string(moved.join("locked/inside")).unwrap(), "x");
        assert_eq!(names(&there), ["album"]);

        // A taken name is refused there too, and both files stay
        fs::write(here.join("album"), "file").unwrap();
        assert!(move_path(&here.join("album"), &moved).is_err());
        assert_eq!(fs::read_to_string(here.join("album")).unwrap(), "file");
        assert_eq!(names(&there), ["album"]);
        clean(&[&here, &there]);
    }

    #[test]
    fn a_failed_move_leaves_the_original_and_no_half_copy() {
        let Some((here, there)) = two_drives("fail") else { return };
        let src = here.join("src");
        fs::create_dir_all(src.join("read-only")).unwrap();
        fs::write(src.join("read-only/file"), "x").unwrap();
        fs::set_permissions(src.join("read-only"), fs::Permissions::from_mode(0o500)).unwrap();
        fifo(&src.join("zz-pipe"));
        assert!(move_path(&src, &there.join("src")).is_err());
        assert!(names(&there).is_empty(), "{:?}", names(&there));
        assert!(src.join("read-only/file").exists() && exists(&src.join("zz-pipe")));

        // Copying the same folder works, without the pipe, and does not wait for it
        let copy = put(&Shared::default(), &src, &there.join("src"), false, |part| rename_new(part, &there.join("src")).map(|()| there.join("src"))).unwrap();
        assert_eq!(copy.left_out, 1);
        assert_eq!(names(&there.join("src")), ["read-only"]);

        // Cancelled on the way: nothing left behind
        let shared = Shared::default();
        shared.cancel.store(true, Relaxed);
        assert!(put(&shared, &src, &there.join("other"), false, |_| unreachable!()).is_err());
        assert_eq!(names(&there), ["src"]);
        clean(&[&here, &there]);
    }

    #[test]
    fn a_bad_copy_is_noticed_and_changed_originals_stay() {
        let dir = sandbox(&std::env::temp_dir(), "compare");
        let (a, b) = (dir.join("a"), dir.join("b"));
        fs::write(&a, "hello").unwrap();
        let copied = Copied { from: a.clone(), to: b.clone(), was: a.symlink_metadata().unwrap() };
        for wrong in ["hellO", "hell", "hello!"] {
            fs::write(&b, wrong).unwrap();
            assert!(compare(&Shared::default(), &copied).is_err(), "{wrong}");
        }
        fs::write(&b, "hello").unwrap();
        compare(&Shared::default(), &copied).unwrap();

        // Written to after it was copied
        fs::write(&a, "hello again").unwrap();
        assert!(remove_originals(&[copied]).is_err());
        assert_eq!(fs::read_to_string(&a).unwrap(), "hello again");
        clean(&[&dir]);
    }

    #[test]
    fn a_drive_that_is_too_small_is_refused_before_copying() {
        let Some((here, there)) = two_drives("room") else { return };
        // A file that claims to be 4 TB and takes no room
        let big = here.join("big");
        if File::create(&big).unwrap().set_len(1 << 42).is_ok() {
            let err = move_path(&big, &there.join("big")).unwrap_err();
            assert!(err.to_string().contains(&format_bytes(1 << 42)), "{err}");
            assert!(big.exists() && names(&there).is_empty());
        }
        clean(&[&here, &there]);
    }
}
