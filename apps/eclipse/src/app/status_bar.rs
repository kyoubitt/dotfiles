//! The line along the bottom: what is shown or selected, what waits to be pasted, the room left on
//! the disk, and a slider for the size of the files.
use std::time::{Duration, Instant};

use super::*;
use crate::fs::drives::Space;
use crate::fs::file_item::format_bytes;
use crate::settings::GridSize;

pub(super) const HEIGHT: f32 = 34.0;
const SLIDER_W: f32 = 120.0;
/// The room left is asked for again this often while the window is drawn.
const FRESH: Duration = Duration::from_secs(5);

/// The room left where the open folder is. Asked for on a thread: a server may take its time.
#[derive(Default)]
pub(super) struct FreeSpace {
    path: PathBuf,
    space: Option<Space>,
    asked: Option<Instant>,
    rx: Option<mpsc::Receiver<(PathBuf, Option<Space>)>>,
}

impl FreeSpace {
    fn of(&mut self, path: &Path, ctx: &egui::Context) -> Option<Space> {
        if let Some(rx) = &self.rx {
            match rx.try_recv() {
                Ok((path, space)) => {
                    (self.path, self.space, self.rx) = (path, space, None);
                }
                Err(mpsc::TryRecvError::Disconnected) => self.rx = None,
                Err(mpsc::TryRecvError::Empty) => {}
            }
        }
        let current = self.path == path;
        if self.rx.is_none() && (!current || self.asked.is_none_or(|t| t.elapsed() > FRESH)) {
            let (tx, rx) = mpsc::channel();
            let (path, ctx) = (path.to_path_buf(), ctx.clone());
            std::thread::spawn(move || {
                let space = Space::of(&path);
                let _ = tx.send((path, space));
                ctx.request_repaint();
            });
            self.rx = Some(rx);
            self.asked = Some(Instant::now());
        }
        self.space.filter(|_| current)
    }
}

impl EclipseApp {
    pub(super) fn shows_status_bar(&self) -> bool {
        self.settings.show_status_bar && !self.picking()
    }

    /// "3 folders, 12 files · 48 MB" for the whole listing.
    fn listing_summary(&self) -> String {
        let folders = self.items.iter().filter(|i| i.is_dir).count();
        let files = self.items.len() - folders;
        let mut parts = Vec::new();
        if folders > 0 {
            parts.push(trn(folders, "{} folder", "{} folders"));
        }
        if files > 0 || folders == 0 {
            parts.push(trn(files, "{} file", "{} files"));
        }
        let mut text = parts.join(", ");
        if files > 0 {
            text.push_str(&format!(" · {}", format_bytes(self.items.iter().filter(|i| !i.is_dir).map(|i| i.size).sum())));
        }
        text
    }

    pub(super) fn render_status_bar(&mut self, ui: &mut egui::Ui) {
        if !self.shows_status_bar() {
            return;
        }
        let theme = self.theme;
        chrome::status_strip(ui, "status_bar", HEIGHT, &theme, |ui| {
            let row = ui.max_rect();
            let y = row.center().y;
            let mut right = row.right();
            let wide = row.width() > 460.0;

            if wide {
                let slider = egui::Rect::from_min_max(egui::pos2(right - SLIDER_W, row.top()), egui::pos2(right, row.bottom()));
                self.zoom_slider(ui, slider);
                right = slider.left() - 18.0;
            }
            let folder = if is_virtual(&self.current_path) { None } else { Some(self.current_path.clone()) };
            if row.width() > 640.0
                && let Some(space) = folder.and_then(|f| self.free_space.of(&f, ui.ctx()))
            {
                let text = trf("{} free", &[&format_bytes(space.free)]);
                let galley = material::truncated(ui, &text, material::FONT_CAPTION, theme.subtext1, 200.0);
                let at = egui::Rect::from_min_max(egui::pos2(right - galley.size().x - 58.0, row.top()), egui::pos2(right, row.bottom()));
                ui.painter().galley(egui::pos2(right - galley.size().x, y - galley.size().y / 2.0), galley, theme.subtext1);
                glass::meter(ui.painter(), egui::pos2(at.left(), y), 48.0, space.fraction(), &theme);
                ui.interact(at, ui.make_persistent_id("free_space"), egui::Sense::hover())
                    .on_hover_text(trf("{} free of {}", &[&format_bytes(space.free), &format_bytes(space.total)]));
                right = at.left() - 20.0;
            }

            // What plugins say (the git branch) and what waits to be pasted sit before that
            let mut notes: Vec<(&str, String)> = Vec::new();
            if let Some((paths, cut)) = &self.clipboard {
                notes.push(if *cut { (icons::CUT, trf("{} ready to move", &[&paths.len()])) } else { (icons::COPY, trf("{} ready to copy", &[&paths.len()])) });
            }
            notes.extend(self.plugins.statuses().iter().map(|s| (s.icon, s.text.to_string())));
            let summary = self.selection_summary();
            let selected = summary.is_some();
            let text = summary.unwrap_or_else(|| if self.loading { tr("Loading…").to_owned() } else { self.listing_summary() });
            let summary = material::truncated(ui, &text, material::FONT_CAPTION, if selected { theme.text } else { theme.subtext1 }, (right - row.left() - 8.0).max(40.0));
            for (icon, note) in notes {
                let galley = material::truncated(ui, &note, material::FONT_CAPTION, theme.subtext1, 180.0);
                let left = right - galley.size().x - 20.0;
                if left < row.left() + summary.size().x + 30.0 {
                    break;
                }
                material::paint_icon(ui.painter(), egui::pos2(left + 6.0, y), icon, material::ICON_XS, theme.subtext1);
                ui.painter().galley(egui::pos2(right - galley.size().x, y - galley.size().y / 2.0), galley, theme.subtext1);
                right = left - 20.0;
            }
            ui.painter().galley(egui::pos2(row.left(), y - summary.size().y / 2.0), summary, theme.text);
        });
    }

    /// Drag or click to size the tiles, or the rows of the list and the compact view.
    fn zoom_slider(&mut self, ui: &mut egui::Ui, rect: egui::Rect) {
        let theme = self.theme;
        let response = ui.interact(rect, ui.make_persistent_id("zoom_slider"), egui::Sense::click_and_drag());
        let track = egui::Rect::from_center_size(rect.center(), egui::vec2(rect.width() - 14.0, 6.0));
        let grid = self.view_mode == ViewMode::Grid;
        let steps = Density::ALL.len() - 1;
        let at = if grid {
            self.settings.grid_size.share()
        } else {
            Density::ALL.iter().position(|d| *d == self.settings.density).unwrap_or(1) as f32 / steps as f32
        };
        if (response.clicked() || response.dragged()) && let Some(pos) = response.interact_pointer_pos() {
            let wanted = ((pos.x - track.left()) / track.width()).clamp(0.0, 1.0);
            if grid {
                self.settings.grid_size = GridSize::from_share(wanted);
            } else {
                self.settings.density = Density::ALL[(wanted * steps as f32).round() as usize];
            }
        }
        let over = material::animate(ui.ctx(), response.id.with("hover"), response.hovered() || response.dragged());
        let knob = egui::pos2(track.left() + track.width() * at, track.center().y);
        ui.painter().rect_filled(track, material::full(track), theme.with_alpha(theme.text, 38));
        ui.painter().rect_filled(track.with_max_x(knob.x.max(track.left() + 6.0)), material::full(track), theme.mauve);
        ui.painter().circle_filled(knob, 7.0 + over, theme.mauve);
        response.on_hover_text(if grid { tr("Icon size") } else { tr("Row height") });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_slider_covers_every_icon_size() {
        assert_eq!(GridSize::from_share(0.0).label(), format!("{} px", GridSize::MIN));
        assert_eq!(GridSize::from_share(1.0).label(), format!("{} px", GridSize::MAX));
        let mut size = GridSize::from_share(0.0);
        while size.can_step(1) {
            assert_eq!(GridSize::from_share(size.share()), size);
            size = size.step(1);
        }
    }
}
