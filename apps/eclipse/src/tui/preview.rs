//! What the column on the right shows: a folder's contents, the start of a text file or a picture.
//! Files are read on a thread, so walking through a folder stays quick.
use std::path::{Path, PathBuf};
use std::sync::mpsc;
use std::time::{Duration, Instant, SystemTime};

use crate::fs::file_item::FileItem;
use crate::fs::{network, props::Properties, scanner};

/// A file that takes longer than this does not keep the next one waiting.
const PATIENCE: Duration = Duration::from_secs(2);
const ROWS: usize = 200;

type Key = (PathBuf, Option<SystemTime>, u64);

pub struct Picture {
    pub png: Vec<u8>,
    pub size: (u32, u32),
}

pub enum What {
    Folder(Vec<FileItem>),
    Text(String),
    Picture(Picture),
    Nothing,
}

pub struct Preview {
    key: Key,
    pub what: What,
    pub facts: Vec<(&'static str, String)>,
}

#[derive(Default)]
pub struct Previews {
    shown: Option<Preview>,
    reading: Option<(Key, Instant, mpsc::Receiver<Preview>)>,
}

impl Previews {
    pub fn reading(&self) -> bool {
        self.reading.is_some()
    }

    /// The preview of `path`, once it is read.
    pub fn of(&self, path: &Path) -> Option<&Preview> {
        self.shown.as_ref().filter(|p| p.key.0 == path)
    }

    /// Have `item` read. True when a preview just arrived.
    pub fn want(&mut self, item: Option<&FileItem>) -> bool {
        let mut fresh = false;
        if let Some((_, _, rx)) = &self.reading {
            match rx.try_recv() {
                Ok(preview) => {
                    self.shown = Some(preview);
                    self.reading = None;
                    fresh = true;
                }
                Err(mpsc::TryRecvError::Disconnected) => self.reading = None,
                Err(mpsc::TryRecvError::Empty) => {}
            }
        }
        let Some(item) = item else { return fresh };
        let key: Key = (item.path.clone(), item.modified, item.size);
        if self.shown.as_ref().is_some_and(|s| s.key == key) || self.reading.as_ref().is_some_and(|(k, since, _)| *k == key || since.elapsed() < PATIENCE) {
            return fresh;
        }
        let (tx, rx) = mpsc::channel();
        self.reading = Some((key.clone(), Instant::now(), rx));
        std::thread::spawn(move || {
            let lost = Preview { key: key.clone(), what: What::Nothing, facts: Vec::new() };
            // A damaged file must only cost its own preview
            let _ = tx.send(std::panic::catch_unwind(|| read(key)).unwrap_or(lost));
        });
        fresh
    }
}

fn read(key: Key) -> Preview {
    let path = &key.0;
    let allowed = network::previews_allowed(path);
    let what = if path.is_dir() {
        let options = scanner::ListOptions { show_hidden: false, sort_by: scanner::SortBy::Name, sort_order: scanner::SortOrder::Ascending, folders_first: true, type_filter: scanner::TypeFilter::All };
        let mut items = scanner::read_directory(path, &options).unwrap_or_default();
        items.truncate(ROWS);
        What::Folder(items)
    } else if !path.is_file() || !allowed {
        What::Nothing
    } else if let Some(picture) = crate::thumbs::large_preview(path).and_then(|image| encode(&image)) {
        What::Picture(picture)
    } else {
        crate::app::first_lines(path, ROWS).map_or(What::Nothing, What::Text)
    };
    // The kind of file, and what that kind adds
    let facts = Properties::load(path).map(|p| p.groups().into_iter().take(1 + p.extra.len()).flat_map(|(_, rows)| rows).collect()).unwrap_or_default();
    Preview { key, what, facts }
}

fn encode(image: &eframe::egui::ColorImage) -> Option<Picture> {
    let [w, h] = image.size.map(|n| n as u32);
    let pixels: Vec<u8> = image.pixels.iter().flat_map(|c| c.to_srgba_unmultiplied()).collect();
    let mut png = std::io::Cursor::new(Vec::new());
    image::RgbaImage::from_raw(w, h, pixels)?.write_to(&mut png, image::ImageFormat::Png).ok()?;
    Some(Picture { png: png.into_inner(), size: (w, h) })
}
