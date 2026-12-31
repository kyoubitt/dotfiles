//! The panel on the right: a preview and the details of the selected file, or of the open folder
//! while nothing is selected. Files are read on a thread, one at a time, so walking through a folder
//! with the arrow keys stays smooth and a slow drive never holds the window up.
use std::time::{Duration, Instant, SystemTime};

use super::*;
use crate::fs::props::Properties;
use crate::ui::code;

pub(super) const WIDTH: f32 = 292.0;
/// The window is narrower than this: the listing needs the room.
const BREAKPOINT: f32 = 900.0;
const PICTURE: f32 = 190.0;
const LINES: usize = 16;
/// A drive that takes longer than this for one file does not keep the next one waiting.
const PATIENCE: Duration = Duration::from_secs(3);

/// The file, and how it was when it was read; a changed one is read again.
type Key = (PathBuf, Option<SystemTime>, u64);

struct Loaded {
    key: Key,
    props: Option<Properties>,
    picture: Option<egui::ColorImage>,
    text: Option<String>,
}

struct Shown {
    key: Key,
    groups: Vec<(&'static str, Vec<(&'static str, String)>)>,
    kind: String,
    picture: Option<egui::TextureHandle>,
    text: Option<String>,
}

#[derive(Default)]
pub(super) struct InfoPanel {
    shown: Option<Shown>,
    reading: Option<(Key, Instant, mpsc::Receiver<Loaded>)>,
}

fn read(key: Key) -> Loaded {
    let path = &key.0;
    let props = Properties::load(path);
    let preview = path.is_file() && network::previews_allowed(path);
    let picture = preview.then(|| crate::thumbs::large_preview(path)).flatten();
    let text = (preview && picture.is_none()).then(|| first_lines(path, LINES)).flatten();
    Loaded { props, picture, text, key }
}

impl InfoPanel {
    fn want(&mut self, item: &FileItem, ctx: &egui::Context) {
        if let Some((_, _, rx)) = &self.reading {
            match rx.try_recv() {
                Ok(loaded) => {
                    self.reading = None;
                    // General, what the kind of file adds, and the dates; the rest is in Properties
                    let groups = loaded.props.as_ref().map(|p| p.groups().into_iter().take(2 + p.extra.len()).collect());
                    self.shown = Some(Shown {
                        groups: groups.unwrap_or_default(),
                        kind: loaded.props.map(|p| p.kind).unwrap_or_default(),
                        picture: loaded.picture.map(|image| ctx.load_texture("info_preview", image, egui::TextureOptions::LINEAR)),
                        text: loaded.text,
                        key: loaded.key,
                    });
                }
                Err(mpsc::TryRecvError::Disconnected) => self.reading = None,
                Err(mpsc::TryRecvError::Empty) => {}
            }
        }
        let key: Key = (item.path.clone(), item.modified, item.size);
        if self.shown.as_ref().is_some_and(|s| s.key == key) || self.reading.as_ref().is_some_and(|(k, since, _)| *k == key || since.elapsed() < PATIENCE) {
            return;
        }
        let (tx, rx) = mpsc::channel();
        self.reading = Some((key.clone(), Instant::now(), rx));
        let ctx = ctx.clone();
        std::thread::spawn(move || {
            // A damaged file must only cost its own preview
            if let Ok(loaded) = std::panic::catch_unwind(|| read(key)) {
                let _ = tx.send(loaded);
            }
            ctx.request_repaint();
        });
    }
}

impl EclipseApp {
    pub(super) fn toggle_info(&mut self) {
        self.settings.show_info = !self.settings.show_info;
        if self.settings.show_info && self.window_width < BREAKPOINT {
            self.set_toast(tr("Make the window wider to see the information panel"));
        }
    }

    pub(super) fn render_info_panel(&mut self, ui: &mut egui::Ui, window_width: f32) {
        self.window_width = window_width;
        let open = self.settings.show_info && !self.picking() && window_width >= BREAKPOINT;
        let t = material::animate_for(ui.ctx(), egui::Id::unique("info_panel_anim"), open, material::GLIDE);
        if t <= 0.001 {
            return;
        }
        let theme = self.theme;
        chrome::info_panel(ui, "info_panel", WIDTH * t, &theme, |ui| {
            ui.set_opacity(t);
            ui.set_min_width(WIDTH - 28.0);
            self.info_contents(ui);
        });
    }

    fn info_contents(&mut self, ui: &mut egui::Ui) {
        let theme = self.theme;
        if self.selection.len() > 1 {
            let text = self.selection_summary().unwrap_or_default();
            ui.add_space(PICTURE * 0.3);
            ui.vertical_centered(|ui| {
                let (rect, _) = ui.allocate_exact_size(egui::Vec2::splat(72.0), egui::Sense::hover());
                material::paint_icon(ui.painter(), rect.center(), icons::SELECT_ALL, 60.0, theme.mauve);
                ui.add_space(10.0);
                ui.label(egui::RichText::new(text).size(material::FONT_BODY).color(theme.text));
            });
            return;
        }
        let picked = self.selection.first().and_then(|i| self.items.get(*i)).cloned();
        let item = match picked {
            Some(item) => item,
            None if is_virtual(&self.current_path) => {
                material::empty_state(ui, &theme, icons::INFO, tr("Select a file to see it here"), None);
                return;
            }
            None => {
                // The open folder; looked up again only when another one is opened
                if self.info_folder.as_ref().is_none_or(|i| i.path != self.current_path) {
                    self.info_folder = FileItem::from_path(&self.current_path);
                }
                let Some(folder) = self.info_folder.clone() else { return };
                folder
            }
        };
        self.info.want(&item, ui.ctx());
        let mut heart = false;
        let mut look = false;
        let looks = !item.is_dir && self.plugins.is_enabled("quick_look");
        let inks = self.code_inks();
        let favourite = self.bookmarks.contains(&item.path);
        let hearts = !self.in_trash();
        let shown = self.info.shown.as_ref().filter(|s| s.key.0 == item.path);
        let thumb = thumb_for(&self.thumbs, &self.folder_icons, &item, self.settings.show_thumbnails);
        egui::ScrollArea::vertical().id_salt("info_scroll").auto_shrink([false, false]).show(ui, |ui| {
            ui.spacing_mut().item_spacing.y = 4.0;
            let (stage, stage_seen) = ui.allocate_exact_size(egui::vec2(ui.available_width(), PICTURE), if looks { egui::Sense::click() } else { egui::Sense::hover() });
            look |= looks && stage_seen.on_hover_cursor(egui::CursorIcon::PointingHand).clicked();
            match shown.and_then(|s| s.picture.as_ref()).or(thumb) {
                Some(picture) => material::paint_thumb(ui, picture, stage.shrink(4.0), material::radius_md()),
                None => {
                    let look = material::item_icon_animated(&item, &theme, 0.0);
                    material::paint_item_icon(ui.painter(), &item, stage.center(), 108.0, look, 1.0);
                }
            }
            let over = ui.rect_contains_pointer(stage);
            if hearts && material::favourite_heart(ui, "info_heart", stage.right_top() + egui::vec2(-18.0, 18.0), favourite, over, &theme) {
                heart = true;
            }
            ui.add_space(6.0);
            ui.vertical_centered(|ui| {
                let name = if item.name.is_empty() { item.path.display().to_string() } else { item.name.clone() };
                ui.add(egui::Label::new(egui::RichText::new(name).size(material::FONT_BODY + 1.0).color(theme.text)).wrap_mode(egui::TextWrapMode::Wrap));
                if let Some(shown) = shown {
                    ui.label(egui::RichText::new(&shown.kind).size(material::FONT_CAPTION).color(theme.subtext1));
                }
            });
            let Some(shown) = shown else { return };
            ui.add_space(6.0);
            for (_, rows) in &shown.groups {
                // The kind is already under the name; a drive that keeps no dates has none to show
                let mut rows = rows.iter().filter(|(l, v)| *l != tr("Type") && !v.is_empty() && v != tr("Unknown")).peekable();
                if rows.peek().is_none() {
                    continue;
                }
                material::divider(ui, &theme);
                for (label, value) in rows {
                    info_row(ui, &theme, label, value);
                }
            }
            if let Some(text) = &shown.text {
                ui.add_space(6.0);
                let id = egui::Id::unique("info_code");
                // Where it was a frame ago, to light up what is under the pointer
                let over = looks && ui.ctx().read_response(id).is_some_and(|r| r.hovered());
                let fill = theme.with_alpha(theme.text, if over { 24 } else { 12 });
                let frame = egui::Frame::new().fill(fill).corner_radius(egui::CornerRadius::same(material::radius_md())).inner_margin(egui::Margin::same(10)).show(ui, |ui| {
                    ui.set_width(ui.available_width());
                    ui.spacing_mut().item_spacing.y = 1.0;
                    let parts = code::parts(text, &item.path);
                    let font = egui::FontId::monospace(12.0);
                    let mut at = 0;
                    // Line by line: cutting off a long one must not cut off those after it
                    for line in text.split('\n') {
                        let job = if line.is_empty() { egui::text::LayoutJob::simple_singleline(" ".to_owned(), font.clone(), theme.text) } else { code::job(text, &parts, at..at + line.len(), &inks, &font) };
                        ui.add(egui::Label::new(job).wrap_mode(egui::TextWrapMode::Truncate).selectable(false));
                        at += line.len() + 1;
                    }
                });
                if looks {
                    let rect = frame.response.rect;
                    look |= ui.interact(rect, id, egui::Sense::click()).on_hover_cursor(egui::CursorIcon::PointingHand).clicked();
                }
            }
        });
        if heart {
            self.toggle_bookmarks(vec![item.path]);
        } else if look {
            self.open_quick_look_of(item);
        }
    }
}

/// A label on the left and its value on the right, on as many lines as it needs.
fn info_row(ui: &mut egui::Ui, theme: &SerpantinumTheme, label: &str, value: &str) {
    const LABEL_W: f32 = 92.0;
    let font = egui::FontId::proportional(material::FONT_CAPTION);
    let width = ui.available_width();
    let label = material::truncated(ui, label, material::FONT_CAPTION, theme.subtext1, LABEL_W - 6.0);
    let job = egui::text::LayoutJob::simple(value.to_owned(), font, theme.text, width - LABEL_W - 4.0);
    let value = ui.painter().layout_job(job);
    let (rect, _) = ui.allocate_exact_size(egui::vec2(width, value.size().y.max(label.size().y) + 4.0), egui::Sense::hover());
    ui.painter().galley(rect.min + egui::vec2(2.0, 2.0), label, theme.subtext1);
    ui.painter().galley(rect.min + egui::vec2(LABEL_W, 2.0), value, theme.text);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_file_is_read_off_the_window_and_again_when_it_changes() {
        let path = std::env::temp_dir().join(format!("eclipse_info_{}.txt", std::process::id()));
        std::fs::write(&path, "first\nsecond\n").unwrap();
        let ctx = egui::Context::default();
        let mut panel = InfoPanel::default();
        let mut settle = |item: &FileItem| {
            for _ in 0..200 {
                panel.want(item, &ctx);
                if panel.shown.as_ref().is_some_and(|s| s.key.2 == item.size) {
                    return panel.shown.as_ref().unwrap().text.clone();
                }
                std::thread::sleep(std::time::Duration::from_millis(10));
            }
            panic!("never read");
        };
        assert_eq!(settle(&FileItem::from_path(&path).unwrap()).as_deref(), Some("first\nsecond"));
        std::fs::write(&path, "changed").unwrap();
        assert_eq!(settle(&FileItem::from_path(&path).unwrap()).as_deref(), Some("changed"));
        std::fs::remove_file(&path).unwrap();
    }
}
