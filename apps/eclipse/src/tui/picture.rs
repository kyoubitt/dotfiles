//! Pictures in terminals that can show them, by the kitty graphics protocol (Ghostty, kitty, WezTerm).
use std::io::{self, Write};
use std::path::{Path, PathBuf};

use base64::Engine as _;
use ratatui::layout::Rect;

use super::preview::Picture;

/// The one picture on screen always has this number.
const ID: u32 = 7531;
/// Small pictures are not blown up further than this.
const ENLARGE: f32 = 2.0;

pub fn supported() -> bool {
    let var = |name: &str| std::env::var(name).unwrap_or_default();
    if !var("TMUX").is_empty() {
        return false;
    }
    let (term, program) = (var("TERM"), var("TERM_PROGRAM"));
    term.contains("kitty") || term.contains("ghostty") || matches!(program.as_str(), "ghostty" | "WezTerm")
}

/// How many columns or rows (the other one follows from the shape), and the column it starts at.
fn fit(size: (u32, u32), area: Rect, cell: (f32, f32)) -> (String, u16) {
    let (w, h) = (size.0.max(1) as f32, size.1.max(1) as f32);
    let (room_w, room_h) = (f32::from(area.width) * cell.0, f32::from(area.height) * cell.1);
    let scale = (room_w / w).min(room_h / h).min(ENLARGE);
    let cols = ((w * scale / cell.0).round() as u16).clamp(1, area.width);
    let left = area.x + (area.width - cols) / 2;
    if room_w / w <= room_h / h || scale == ENLARGE {
        (format!("c={cols}"), left)
    } else {
        (format!("r={}", ((h * scale / cell.1).floor() as u16).clamp(1, area.height)), left)
    }
}

/// How many rows of `area` the picture takes.
pub fn rows(size: (u32, u32), area: Rect, cell: (f32, f32)) -> u16 {
    let (w, h) = (size.0.max(1) as f32, size.1.max(1) as f32);
    let scale = (f32::from(area.width) * cell.0 / w).min(f32::from(area.height) * cell.1 / h).min(ENLARGE);
    ((h * scale / cell.1).ceil() as u16).clamp(1, area.height.max(1))
}

#[derive(Default)]
pub struct Screen {
    shown: Option<(PathBuf, Rect, usize)>,
}

impl Screen {
    /// Bring the picture on screen in line with `want`.
    pub fn sync(&mut self, out: &mut impl Write, want: Option<(&Path, &Picture, Rect)>, cell: (f32, f32)) -> io::Result<()> {
        let key = want.map(|(path, picture, area)| (path.to_path_buf(), area, picture.png.len()));
        if self.shown == key {
            return Ok(());
        }
        if self.shown.take().is_some() {
            write!(out, "\x1b_Ga=d,d=I,i={ID},q=2\x1b\\")?;
        }
        if let Some((_, picture, area)) = want.filter(|(_, _, area)| area.width > 1 && area.height > 1) {
            let (size, left) = fit(picture.size, area, cell);
            let data = base64::engine::general_purpose::STANDARD.encode(&picture.png);
            write!(out, "\x1b[{};{}H", area.y + 1, left + 1)?;
            let mut parts = data.as_bytes().chunks(4096).peekable();
            let mut head = format!("a=T,f=100,i={ID},{size},C=1,q=2,");
            while let Some(part) = parts.next() {
                write!(out, "\x1b_G{head}m={};", u8::from(parts.peek().is_some()))?;
                out.write_all(part)?;
                write!(out, "\x1b\\")?;
                head.clear();
            }
        }
        self.shown = key;
        out.flush()
    }

    /// The screen was wiped, and the picture with it.
    pub fn forget(&mut self) {
        self.shown = None;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_picture_keeps_its_shape_and_stays_inside() {
        let area = Rect::new(40, 2, 40, 20);
        let cell = (10.0, 20.0);
        assert_eq!(fit((1600, 900), area, cell), ("c=40".to_owned(), 40));
        assert_eq!((rows((1600, 900), area, cell), rows((200, 1000), area, cell), rows((50, 50), area, cell)), (12, 20, 5));
        // Tall: the height decides, and it stands in the middle
        assert_eq!(fit((200, 1000), area, cell), ("r=20".to_owned(), 56));
        // Small ones only grow so far
        assert_eq!(fit((50, 50), area, cell), ("c=10".to_owned(), 55));
    }

    #[test]
    fn one_picture_replaces_the_other() {
        let mut screen = Screen::default();
        let picture = Picture { png: vec![7; 9000], size: (10, 10) };
        let area = Rect::new(0, 0, 10, 10);
        let mut out = Vec::new();
        screen.sync(&mut out, Some((Path::new("/a"), &picture, area)), (10.0, 20.0)).unwrap();
        let text = String::from_utf8(out).unwrap();
        assert_eq!((text.matches("a=T").count(), text.matches("m=1;").count(), text.matches("m=0;").count()), (1, 2, 1));
        let mut out = Vec::new();
        screen.sync(&mut out, Some((Path::new("/a"), &picture, area)), (10.0, 20.0)).unwrap();
        assert!(out.is_empty());
        screen.sync(&mut out, None, (10.0, 20.0)).unwrap();
        assert!(String::from_utf8(out).unwrap().contains("a=d"));
    }
}
