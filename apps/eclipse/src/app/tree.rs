//! The sidebar as a tree of folders. A folder's subfolders are read on a thread when it is opened,
//! and again now and then while it is; the open folder is unfolded and kept in view.
use std::time::{Duration, Instant};

use super::*;

const ROW: f32 = 34.0;
const INDENT: f32 = 16.0;
const REFRESH: Duration = Duration::from_secs(4);

#[derive(Clone)]
struct Folder {
    path: PathBuf,
    name: String,
    hidden: bool,
}

pub(super) struct Tree {
    open: HashSet<PathBuf>,
    inside: HashMap<PathBuf, Vec<Folder>>,
    reading: HashSet<PathBuf>,
    tx: mpsc::Sender<(PathBuf, Vec<Folder>)>,
    rx: mpsc::Receiver<(PathBuf, Vec<Folder>)>,
    /// The folder the tree was last unfolded to, and whether its row still has to come into view.
    revealed: PathBuf,
    scroll: bool,
    refreshed: Instant,
}

impl Default for Tree {
    fn default() -> Self {
        let (tx, rx) = mpsc::channel();
        Self { open: HashSet::new(), inside: HashMap::new(), reading: HashSet::new(), tx, rx, revealed: PathBuf::new(), scroll: false, refreshed: Instant::now() }
    }
}

fn subfolders(dir: &Path) -> Vec<Folder> {
    let mut found: Vec<Folder> = std::fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| e.file_type().is_ok_and(|t| t.is_dir() || t.is_symlink() && e.path().is_dir()))
        .map(|e| {
            let name = e.file_name().to_string_lossy().into_owned();
            Folder { path: e.path(), hidden: name.starts_with('.'), name }
        })
        .collect();
    found.sort_by(|a, b| natural_cmp(&a.name, &b.name));
    found
}

impl Tree {
    fn read(&mut self, dirs: Vec<PathBuf>, ctx: &egui::Context) {
        let dirs: Vec<PathBuf> = dirs.into_iter().filter(|d| self.reading.insert(d.clone())).collect();
        if dirs.is_empty() {
            return;
        }
        let (tx, ctx) = (self.tx.clone(), ctx.clone());
        std::thread::spawn(move || {
            for dir in dirs {
                let folders = subfolders(&dir);
                if tx.send((dir, folders)).is_err() {
                    return;
                }
                ctx.request_repaint();
            }
        });
    }

    fn poll(&mut self, ctx: &egui::Context) {
        while let Ok((dir, folders)) = self.rx.try_recv() {
            self.reading.remove(&dir);
            self.inside.insert(dir, folders);
        }
        let missing = self.open.iter().filter(|d| !self.inside.contains_key(*d)).cloned().collect();
        self.read(missing, ctx);
        if self.refreshed.elapsed() > REFRESH {
            self.refreshed = Instant::now();
            let again = self.open.iter().filter(|d| !network::is_remote(d)).cloned().collect();
            self.read(again, ctx);
        }
    }

    /// Unfold everything above `path`, from the innermost root that holds it.
    fn reveal(&mut self, path: &Path, roots: &[Folder]) {
        if self.revealed == path {
            return;
        }
        self.revealed = path.to_path_buf();
        let Some(root) = roots.iter().filter(|r| path.starts_with(&r.path)).max_by_key(|r| r.path.components().count()) else { return };
        self.open.extend(path.ancestors().skip(1).take_while(|a| a.starts_with(&root.path)).map(Path::to_path_buf));
        self.scroll = true;
    }

    /// The rows in order, each with its depth.
    fn rows(&self, roots: &[Folder], show_hidden: bool) -> Vec<(usize, Folder)> {
        fn add(tree: &Tree, folder: &Folder, depth: usize, show_hidden: bool, out: &mut Vec<(usize, Folder)>) {
            out.push((depth, folder.clone()));
            if tree.open.contains(&folder.path) {
                for child in tree.inside.get(&folder.path).into_iter().flatten() {
                    // A hidden folder still shows on the way to the open one
                    if show_hidden || !child.hidden || tree.revealed.starts_with(&child.path) {
                        add(tree, child, depth + 1, show_hidden, out);
                    }
                }
            }
        }
        let mut out = Vec::new();
        for root in roots {
            add(self, root, 0, show_hidden, &mut out);
        }
        out
    }
}

impl EclipseApp {
    pub(super) fn toggle_tree(&mut self) {
        self.settings.sidebar_tree = !self.settings.sidebar_tree;
        self.settings.show_sidebar = true;
        // Unfolded to the open folder afresh
        self.tree.revealed = PathBuf::new();
    }

    fn tree_roots(&self) -> Vec<Folder> {
        let folder = |path: &Path, name: String| Folder { path: path.to_path_buf(), name, hidden: false };
        let home = crate::home::home_dir().map(|h| h.canonicalize().unwrap_or(h));
        let mut roots: Vec<Folder> = home.iter().map(|h| folder(h, tr("Home").to_owned())).collect();
        roots.push(folder(Path::new("/"), tr("Computer").to_owned()));
        for place in self.places.iter().filter(|p| p.drive.as_ref().is_some_and(|d| d.mounted && d.removable)) {
            roots.push(folder(&place.path, place.name.clone()));
        }
        roots
    }

    pub(super) fn render_tree(&mut self, ui: &mut egui::Ui) {
        let theme = self.theme;
        let roots = self.tree_roots();
        self.tree.poll(ui.ctx());
        if !is_virtual(&self.current_path) {
            let here = self.current_path.clone();
            self.tree.reveal(&here, &roots);
        }
        let rows = self.tree.rows(&roots, self.show_hidden);
        let (mut toggle, mut go, mut new_tab, mut menu) = (None, None, None, None);
        if material::nav_item_with(ui, "tree_back", icons::CHEVRON_LEFT, tr("Places"), &theme, false, 0.0).clicked() {
            self.settings.sidebar_tree = false;
        }
        material::divider(ui, &theme);
        egui::ScrollArea::vertical().id_salt("tree_scroll").auto_shrink([false, false]).show(ui, |ui| {
            ui.spacing_mut().item_spacing.y = 1.0;
            for (depth, folder) in &rows {
                let (rect, _) = ui.allocate_exact_size(egui::vec2(ui.available_width(), ROW), egui::Sense::hover());
                let here = folder.path == self.current_path;
                if here && self.tree.scroll && self.tree.reading.is_empty() {
                    ui.scroll_to_rect(rect, Some(egui::Align::Center));
                    self.tree.scroll = false;
                }
                if !ui.is_rect_visible(rect) {
                    continue;
                }
                let id = ui.make_persistent_id(("tree", depth, &folder.path));
                let resp = ui.interact(rect, id, egui::Sense::click());
                self.drop_zones.push(dnd::DropZone { rect, dest: folder.path.clone() });
                let radius = egui::CornerRadius::same(material::radius_md());
                if here {
                    ui.painter().rect_filled(rect, radius, theme.tint(material::ALPHA_SEL_BG));
                } else if resp.hovered() {
                    ui.painter().rect_filled(rect, radius, theme.with_alpha(theme.text, material::ALPHA_HOVER));
                }
                // Deep folders stop moving right while there is still room for a name
                let x = rect.left() + (*depth as f32 * INDENT).min(rect.width() - 130.0);
                let y = rect.center().y;
                let open = self.tree.open.contains(&folder.path);
                let leaf = self.tree.inside.get(&folder.path).is_some_and(Vec::is_empty);
                if !leaf {
                    let arrow = egui::Rect::from_center_size(egui::pos2(x + 13.0, y), egui::vec2(22.0, ROW));
                    let turn = ui.interact(arrow, id.with("arrow"), egui::Sense::click());
                    let color = if turn.hovered() { theme.text } else { theme.subtext0 };
                    material::paint_icon(ui.painter(), arrow.center(), if open { icons::CHEVRON_DOWN } else { icons::CHEVRON_RIGHT }, material::ICON_SM, color);
                    if turn.clicked() {
                        toggle = Some(folder.path.clone());
                    }
                }
                let icon = egui::pos2(x + 35.0, y);
                match (depth, folder.path.parent()) {
                    (0, None) => material::paint_icon(ui.painter(), icon, icons::STORAGE, material::ICON_MD, theme.subtext1),
                    (0, _) if roots.first().is_some_and(|r| r.path == folder.path) => material::paint_icon(ui.painter(), icon, icons::HOME, material::ICON_MD, theme.subtext1),
                    _ => {
                        let color = crate::fs::places::folder_color(&folder.path).map_or(theme.blue, |[r, g, b]| egui::Color32::from_rgb(r, g, b));
                        material::paint_folder(ui.painter(), icon, material::ICON_MD, color);
                    }
                }
                material::paint_label(ui, x + 51.0, y, &folder.name, material::FONT_BODY - 0.5, if here { theme.text } else { theme.subtext1 }, rect.right() - x - 57.0);
                if resp.double_clicked() {
                    toggle = Some(folder.path.clone());
                } else if resp.clicked() {
                    go = Some(folder.path.clone());
                }
                if resp.middle_clicked() {
                    new_tab = Some(folder.path.clone());
                }
                if resp.secondary_clicked() && let Some(pos) = resp.interact_pointer_pos() {
                    menu = Some((pos, folder.path.clone()));
                }
            }
        });
        if let Some(path) = toggle && !self.tree.open.remove(&path) {
            self.tree.open.insert(path);
        }
        if let Some(path) = go {
            self.close_search();
            self.navigate_to(path);
        }
        if let Some(path) = new_tab {
            self.new_tab(path);
        }
        if let Some((pos, path)) = menu {
            self.open_menu(ui.ctx(), pos, MenuTarget::Place(path, None));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unfolds_to_the_open_folder() {
        let base = std::env::temp_dir().join(format!("eclipse_tree_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&base);
        std::fs::create_dir_all(base.join("a2/.deep/end")).unwrap();
        std::fs::create_dir_all(base.join("a10")).unwrap();
        std::fs::create_dir_all(base.join(".secret")).unwrap();
        std::fs::write(base.join("file"), "").unwrap();
        let ctx = egui::Context::default();
        let roots = [Folder { path: base.clone(), name: "root".to_owned(), hidden: false }];
        let mut tree = Tree::default();
        tree.reveal(&base.join("a2/.deep/end"), &roots);
        for _ in 0..200 {
            tree.poll(&ctx);
            if tree.reading.is_empty() {
                break;
            }
            std::thread::sleep(Duration::from_millis(5));
        }
        let rows: Vec<(usize, String)> = tree.rows(&roots, false).into_iter().map(|(d, f)| (d, f.name)).collect();
        let row = |d: usize, n: &str| (d, n.to_owned());
        assert_eq!(rows, [row(0, "root"), row(1, "a2"), row(2, ".deep"), row(3, "end"), row(1, "a10")]);
        assert_eq!(tree.rows(&roots, true).len(), 6);
        std::fs::remove_dir_all(&base).unwrap();
    }
}
