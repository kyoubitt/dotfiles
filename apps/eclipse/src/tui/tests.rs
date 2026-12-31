//! Presses keys and looks at the files and at a pretend screen. Only in temporary folders.
use std::fs;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::PermissionsExt;
use std::path::PathBuf;
use std::time::{Duration, Instant};

use ratatui::Terminal;
use ratatui::backend::TestBackend;
use ratatui::crossterm::event::{KeyCode, KeyEvent, KeyModifiers, MouseButton, MouseEvent, MouseEventKind};

use super::state::{App, Ask, Want};
use super::view::{self, Ink};
use crate::settings::Settings;
use crate::ui::theme::SerpantinumTheme;

struct Bench {
    dir: PathBuf,
    app: App,
}

impl Drop for Bench {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.dir);
    }
}

impl Bench {
    /// one.txt, two.txt, three.txt, and the folders in (with inner.txt) and out.
    fn new(name: &str) -> Self {
        let dir = std::env::temp_dir().join(format!("eclipse_tui_{name}_{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        for folder in ["in", "out"] {
            fs::create_dir_all(dir.join(folder)).unwrap();
        }
        for file in ["one.txt", "two.txt", "three.txt", "in/inner.txt"] {
            fs::write(dir.join(file), file).unwrap();
        }
        let dir = dir.canonicalize().unwrap();
        let app = App::new(dir.clone(), Settings::default(), false);
        Self { dir, app }
    }

    fn press(&mut self, code: KeyCode, mods: KeyModifiers) {
        self.app.key(KeyEvent::new(code, mods));
    }

    /// Types `keys`, one at a time. `\n` is Enter and `\x1b` Esc.
    fn keys(&mut self, keys: &str) {
        for c in keys.chars() {
            let code = match c {
                '\n' => KeyCode::Enter,
                '\x1b' => KeyCode::Esc,
                c => KeyCode::Char(c),
            };
            self.press(code, if c.is_ascii_uppercase() { KeyModifiers::SHIFT } else { KeyModifiers::NONE });
        }
    }

    fn on(&mut self, name: &str) {
        self.press(KeyCode::Home, KeyModifiers::NONE);
        while self.here() != name {
            let before = self.app.tab().cursor;
            self.keys("j");
            assert_ne!(self.app.tab().cursor, before, "{name} is not listed in {:?}", self.names());
        }
    }

    fn here(&self) -> String {
        self.app.tab().here().map(|i| i.name.clone()).unwrap_or_default()
    }

    fn names(&self) -> Vec<String> {
        let tab = self.app.tab();
        (0..tab.len()).map(|i| tab.row(i).unwrap().name.clone()).collect()
    }

    /// Lets the running jobs finish, or stop at a question.
    fn settle(&mut self) {
        let since = Instant::now();
        loop {
            self.app.tick();
            if !self.app.busy() || self.app.ask.is_some() {
                return;
            }
            assert!(since.elapsed() < Duration::from_secs(20), "still busy");
            std::thread::sleep(Duration::from_millis(5));
        }
    }

    fn there(&self, name: &str) -> bool {
        self.dir.join(name).symlink_metadata().is_ok()
    }

    fn text(&self, name: &str) -> String {
        fs::read_to_string(self.dir.join(name)).unwrap()
    }

    fn screen(&mut self, w: u16, h: u16) -> String {
        let mut screen = Terminal::new(TestBackend::new(w, h)).unwrap();
        let ink = Ink::new(&SerpantinumTheme::default());
        screen.draw(|f| { view::draw(f, &mut self.app, &ink, Some((10.0, 20.0))); }).unwrap();
        let buffer = screen.backend().buffer();
        (0..h).map(|y| (0..w).map(|x| buffer[(x, y)].symbol()).collect::<String>() + "\n").collect()
    }
}

#[test]
fn moving_around() {
    let mut b = Bench::new("move");
    assert_eq!(b.names(), ["in", "out", "one.txt", "three.txt", "two.txt"]);
    b.keys("\n");
    assert_eq!(b.names(), ["inner.txt"]);
    // Going up lands on the folder it came from
    b.on("inner.txt");
    b.keys("h");
    assert_eq!(b.here(), "in");
    b.keys("G");
    assert_eq!(b.here(), "two.txt");
    b.keys("jjj");
    assert_eq!(b.here(), "two.txt");
    b.keys("gkk");
    assert_eq!(b.here(), "in");
    b.press(KeyCode::Char('d'), KeyModifiers::CONTROL);
    assert!(b.there("in") && b.names().len() == 5, "Ctrl+D scrolls, it must not delete");
    // Filter, then Esc brings everything back
    b.keys("/tw\n");
    assert_eq!(b.names(), ["two.txt"]);
    b.keys("\x1b");
    assert_eq!(b.names().len(), 5);
    // Hidden files
    fs::write(b.dir.join(".secret"), "").unwrap();
    b.keys(".");
    assert!(b.names().contains(&".secret".to_owned()));
    b.keys(".");
    assert!(!b.names().contains(&".secret".to_owned()));
    // Sorting by size, biggest last and then first
    fs::write(b.dir.join("one.txt"), "x".repeat(5000)).unwrap();
    b.keys(",s");
    assert_eq!(b.names().iter().position(|n| n == "one.txt"), Some(4));
    b.keys(",r");
    assert_eq!(b.names().iter().position(|n| n == "one.txt"), Some(2));
}

#[test]
fn copying_moving_and_undoing() {
    let mut b = Bench::new("copy");
    b.on("one.txt");
    b.keys("  ");
    assert_eq!(b.app.tab().marks(), 2);
    b.keys("y");
    b.on("out");
    b.keys("lp");
    b.settle();
    assert_eq!((b.text("out/one.txt"), b.text("out/three.txt")), ("one.txt".to_owned(), "three.txt".to_owned()));
    assert!(b.there("one.txt") && !b.there("out/two.txt"));
    b.keys("u");
    b.settle();
    assert!(!b.there("out/one.txt") && !b.there("out/three.txt") && b.there("one.txt"));
    b.press(KeyCode::Char('r'), KeyModifiers::CONTROL);
    b.settle();
    assert!(b.there("out/one.txt"));
    // Cut
    b.keys("h");
    b.on("two.txt");
    b.keys("x");
    b.on("out");
    b.keys("lp");
    b.settle();
    assert!(!b.there("two.txt") && b.there("out/two.txt"));
    b.keys("u");
    b.settle();
    assert!(b.there("two.txt") && !b.there("out/two.txt"));
    // A copy in the same folder gets a name of its own
    b.keys("h");
    b.on("two.txt");
    b.keys("yp");
    b.settle();
    assert_eq!(b.names().len(), 6);
    assert_eq!(b.text("two.txt"), "two.txt");
}

#[test]
fn a_taken_name_is_a_question() {
    let mut b = Bench::new("taken");
    let clash = |b: &mut Bench| {
        fs::write(b.dir.join("out/one.txt"), "old").unwrap();
        b.app.read();
        b.on("one.txt");
        b.keys("y");
        b.on("out");
        b.keys("lp");
        b.settle();
        assert!(matches!(b.app.ask, Some(Ask::Conflict(_))));
        assert_eq!(b.text("out/one.txt"), "old", "nothing is replaced before the answer");
    };
    clash(&mut b);
    let screen = b.screen(100, 24);
    assert!(screen.contains("already exists") && screen.contains("Keep both") && !screen.contains("Merge"), "{screen}");
    // Any other key is no answer
    b.keys("yz\n");
    assert!(matches!(b.app.ask, Some(Ask::Conflict(_))));
    b.keys("s");
    b.settle();
    assert_eq!(b.text("out/one.txt"), "old");
    b.keys("h");
    clash(&mut b);
    b.keys("k");
    b.settle();
    assert_eq!((b.text("out/one.txt"), b.names().len()), ("old".to_owned(), 2));
    b.keys("h");
    clash(&mut b);
    b.keys("\x1b");
    b.settle();
    assert_eq!(b.text("out/one.txt"), "old");
    b.keys("h");
    clash(&mut b);
    b.keys("r");
    b.settle();
    assert_eq!(b.text("out/one.txt"), "one.txt");
    // The replaced one was only put in the trash
    b.keys("u");
    b.settle();
    assert_eq!(b.text("out/one.txt"), "old");
}

#[test]
fn deleting() {
    let mut b = Bench::new("delete");
    b.on("one.txt");
    b.keys("d");
    assert!(!b.there("one.txt"));
    b.keys("u");
    b.settle();
    assert_eq!(b.text("one.txt"), "one.txt");
    // For good: only a clear yes counts
    for keys in ["D", "D\n", "Dn", "D\x1b", "Dd", "DD", "D "] {
        b.app.ask = None;
        b.on("one.txt");
        b.keys(keys);
        b.settle();
        assert!(b.there("one.txt"), "{keys:?} deleted it");
    }
    b.app.ask = None;
    b.press(KeyCode::Delete, KeyModifiers::SHIFT);
    assert!(matches!(b.app.ask, Some(Ask::Sure { .. })) && b.there("one.txt"));
    b.keys("y");
    b.settle();
    assert!(!b.there("one.txt"));
    assert_eq!(b.names().len(), 4);
    // Rows a filter hides are never touched
    b.press(KeyCode::Char('a'), KeyModifiers::CONTROL);
    b.keys("/three\n");
    assert_eq!(b.app.tab().marks(), 1);
    b.keys("d\x1b");
    assert!(!b.there("three.txt") && b.there("two.txt") && b.there("in"));
}

#[test]
fn making_and_renaming() {
    let mut b = Bench::new("make");
    b.keys("anew file.md\n");
    assert!(b.dir.join("new file.md").is_file());
    assert_eq!(b.here(), "new file.md");
    b.keys("afolder/\n");
    assert!(b.dir.join("folder").is_dir());
    b.keys("u");
    b.settle();
    assert!(!b.there("folder"));
    // A name in use or one that leads elsewhere is refused, and what was typed stays
    for bad in ["one.txt", "../up", "a/b", "..", "", "in/"] {
        b.keys(&format!("a{bad}\n"));
        assert!(matches!(&b.app.ask, Some(Ask::Line { error: Some(_), text, .. }) if text == bad), "{bad:?} was taken");
        b.keys("\x1b");
    }
    assert_eq!(b.text("one.txt"), "one.txt");
    assert!(!b.dir.parent().unwrap().join("up").exists());
    // The cursor stands before the extension
    b.on("one.txt");
    b.keys("r!\n");
    assert_eq!((b.there("one.txt"), b.text("one!.txt")), (false, "one.txt".to_owned()));
    b.keys("r");
    for _ in 0..20 {
        b.press(KeyCode::Backspace, KeyModifiers::NONE);
    }
    b.keys("two\n");
    assert!(matches!(&b.app.ask, Some(Ask::Line { error: Some(_), .. })), "it would have replaced two.txt");
    b.keys("\x1b");
    assert_eq!((b.text("two.txt"), b.text("one!.txt")), ("two.txt".to_owned(), "one.txt".to_owned()));
    b.keys("u");
    b.settle();
    assert!(b.there("one.txt"));
    // Pasted text is only ever typed text
    b.app.pasted("Dy");
    assert!(b.app.ask.is_none());
    b.keys("a");
    b.app.pasted("pasted\nDy");
    b.keys("\n");
    assert!(b.there("pasted"));
}

#[test]
fn strange_names_and_closed_folders() {
    let mut b = Bench::new("strange");
    let evil = "a\x1b]0;hi\x07\nb\u{202e}txt";
    fs::write(b.dir.join(evil), "x").unwrap();
    fs::write(b.dir.join(std::ffi::OsStr::from_bytes(b"bad\xff.txt")), "x").unwrap();
    fs::write(b.dir.join("-rf 'q' \"$HOME\""), "x").unwrap();
    std::os::unix::fs::symlink("nowhere", b.dir.join("broken")).unwrap();
    b.app.read();
    assert_eq!(b.names().len(), 9);
    for (w, h) in [(120, 30), (70, 12), (30, 8)] {
        let screen = b.screen(w, h);
        assert!(!screen.contains(['\x1b', '\x07', '\u{202e}']), "{screen:?}");
    }
    // Copied and trashed like any other
    b.press(KeyCode::Char('a'), KeyModifiers::CONTROL);
    b.on("in");
    b.keys(" "); // not the folder it goes into
    b.keys("y");
    b.on("in");
    b.keys("lp");
    b.settle();
    assert!(b.dir.join("in").join(evil).is_file() && b.dir.join("in/broken").is_symlink());
    b.press(KeyCode::Char('a'), KeyModifiers::CONTROL);
    b.keys("d");
    assert!(b.names().is_empty());
    b.keys("u");
    b.settle();
    assert!(b.dir.join("in").join(evil).is_file());
    // No permission
    b.keys("h");
    fs::set_permissions(b.dir.join("out"), fs::Permissions::from_mode(0o000)).unwrap();
    b.on("out");
    b.keys("l");
    let screen = b.screen(120, 20);
    fs::set_permissions(b.dir.join("out"), fs::Permissions::from_mode(0o500)).unwrap();
    assert!(screen.contains("permission"), "{screen}");
    b.app.read();
    b.keys("anope\n");
    assert!(matches!(&b.app.ask, Some(Ask::Line { error: Some(_), .. })));
    fs::set_permissions(b.dir.join("out"), fs::Permissions::from_mode(0o700)).unwrap();
    b.keys("\x1b");
    // The open folder goes away
    fs::remove_dir(b.dir.join("out")).unwrap();
    b.app.read();
    assert_eq!(b.app.tab().path, b.dir);
}

#[test]
fn tabs_search_places_and_quitting() {
    let mut b = Bench::new("tabs");
    b.keys("t");
    b.on("in");
    b.keys("l");
    b.keys("1");
    assert_eq!((b.app.active, b.app.tab().path.clone()), (0, b.dir.clone()));
    b.keys("2");
    assert_eq!(b.names(), ["inner.txt"]);
    let screen = b.screen(100, 20);
    assert!(screen.contains("1 eclipse_tui") && screen.contains("2 in"), "{screen}");
    b.press(KeyCode::Char('w'), KeyModifiers::CONTROL);
    assert_eq!((b.app.tabs.len(), b.app.done), (1, false));
    // Search below the folder, and act on what it found
    b.keys("sinner\n");
    b.settle();
    assert_eq!(b.names(), ["inner.txt"]);
    b.keys("d");
    assert!(!b.there("in/inner.txt"));
    b.keys("u");
    b.settle();
    b.keys("\x1b\x1b");
    assert_eq!(b.names().len(), 5);
    // Favourites are the same ones as in the window
    b.on("out");
    b.keys("f");
    assert!(crate::fs::places::Place::load_bookmarks().contains(&b.dir.join("out")));
    b.keys("r-side\n");
    assert!(crate::fs::places::Place::load_bookmarks().contains(&b.dir.join("out-side")));
    b.keys("bG");
    let screen = b.screen(100, 30);
    assert!(screen.contains("Go to") && screen.contains("Home"), "{screen}");
    b.keys("f");
    b.keys("\x1b");
    b.on("out-side");
    b.keys("f");
    assert!(!crate::fs::places::Place::load_bookmarks().contains(&b.dir.join("out-side")));
    b.keys("!");
    assert!(matches!(b.app.want.take(), Some(Want::Shell(_))));
    b.keys("q");
    assert!(b.app.done);
}

#[test]
fn it_draws_at_any_size() {
    let mut b = Bench::new("sizes");
    for n in 0..60 {
        fs::write(b.dir.join(format!("file with a rather long name {n:02} 日本語.txt")), "hello\tthere\n").unwrap();
    }
    b.app.read();
    b.keys("t G");
    b.settle();
    for keys in ["", "?", "\x1b,", "\x1bb", "\x1bD", "\x1ba long name that goes on and on and on", "\x1b/file"] {
        b.keys(keys);
        for w in [1, 2, 4, 9, 20, 39, 56, 57, 90, 200] {
            for h in [1, 2, 3, 4, 7, 24, 50] {
                b.screen(w, h);
            }
        }
    }
    b.keys("\x1b");
    b.settle();
    let screen = b.screen(120, 24);
    assert!(screen.contains("hello    there"), "{screen}");
    // The cursor stays in sight all the way
    for _ in 0..64 {
        let name = b.here();
        assert!(b.screen(50, 9).contains(&name.chars().take(20).collect::<String>()), "{name}");
        b.keys("k");
    }
}

#[test]
fn the_mouse() {
    let mut b = Bench::new("mouse");
    b.screen(120, 24);
    let click = |b: &mut Bench, x, y| b.app.mouse(MouseEvent { kind: MouseEventKind::Down(MouseButton::Left), column: x, row: y, modifiers: KeyModifiers::NONE });
    let list = b.app.spots.list;
    click(&mut b, list.x + 3, list.y + 3);
    assert_eq!(b.here(), "three.txt");
    click(&mut b, list.x + 3, list.y);
    click(&mut b, list.x + 3, list.y);
    assert_eq!(b.names(), ["inner.txt"]);
    // Below the last row there is nothing
    b.screen(120, 24);
    click(&mut b, list.x + 3, list.y + 9);
    assert_eq!(b.here(), "inner.txt");
    // The column on the left goes to the folder clicked
    let left = b.app.spots.parent;
    click(&mut b, left.x + 2, left.y + 1);
    assert_eq!(b.app.tab().path, b.dir.join("out"));
}

#[test]
fn arguments() {
    let args = |list: &[&str]| super::parse(&list.iter().map(|s| (*s).to_owned()).collect::<Vec<_>>());
    let all = args(&["/tmp", "--cwd-file", "/x"]).unwrap();
    assert_eq!((all.folder, all.cwd_file), (Some("/tmp".into()), Some("/x".into())));
    assert_eq!(args(&["--cwd-file=/y"]).unwrap().cwd_file, Some("/y".into()));
    assert!(args(&["--cwd-file"]).is_err() && args(&["--nope"]).is_err() && args(&["a", "b"]).is_err());
}
