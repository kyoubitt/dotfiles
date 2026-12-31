//! Split view: two folders side by side. The side in use lives in the `EclipseApp` fields everything
//! else already reads; the other one is a `Pane`, swapped in whenever it has to be drawn or kept
//! up to date, so both sides are drawn, watched and dropped onto by the very same code. A press
//! anywhere in the other side makes it the one in use before anything handles that press.
use super::*;

/// Narrower than this only the side in use is shown.
const SPLIT_MIN: f32 = 520.0;
const HEADER: f32 = 34.0;
/// The gap between the sides, which is also the handle that shares the room out.
const HANDLE: f32 = 12.0;
/// How much of its colour the side not in use keeps.
const IDLE: f32 = 0.78;

/// Everything that belongs to one side.
pub(super) struct Pane {
    pane_id: u64,
    pub(super) current_path: PathBuf,
    pub(super) items: Vec<FileItem>,
    pub(super) selected_index: Option<usize>,
    pub(super) selection: BTreeSet<usize>,
    anchor: Option<usize>,
    last_cursor: Option<usize>,
    pending_reload: Option<(PathBuf, mpsc::Receiver<std::io::Result<Vec<FileItem>>>)>,
    loading: bool,
    restore_selection: Option<(Vec<PathBuf>, Option<PathBuf>, bool)>,
    pub(super) last_item_rects: Vec<(usize, egui::Rect)>,
    pub(super) dnd_view: egui::Rect,
    pub(super) pane_rect: egui::Rect,
    error_message: Option<String>,
    back_history: Vec<PathBuf>,
    forward_history: Vec<PathBuf>,
    search_query: String,
    search_root: Option<PathBuf>,
    search: Search,
    search_unconfirmed: HashSet<PathBuf>,
    show_search: bool,
    type_filter: TypeFilter,
    view_mode: ViewMode,
    sort_by: SortBy,
    sort_order: SortOrder,
    is_editing_path: bool,
    path_input: String,
    motion: listing_motion::ListingMotion,
    scrolled: f32,
    landing: Option<f32>,
    pub(super) visible_rows: std::ops::Range<usize>,
    grid_cols: usize,
    scroll_to_selected: bool,
    drag_select: Option<DragSelect>,
    last_rubberband: Option<egui::Rect>,
    /// Hidden files and folders first, as the listing was made; when they changed it is read again.
    listed_with: (bool, bool),
}

/// The other side of a tab that is not on screen, and whether the side in use is the right one.
pub(super) struct ParkedPane {
    pane: Box<Pane>,
    focus_right: bool,
}

impl Pane {
    pub(super) fn shows_tiles(&self) -> bool {
        self.view_mode == ViewMode::Grid
    }
}

macro_rules! swap_fields {
    ($a:expr, $b:expr, $($field:ident),* $(,)?) => { $(std::mem::swap(&mut $a.$field, &mut $b.$field);)* };
}

impl EclipseApp {
    fn swap_panes(&mut self) {
        let Some(mut other) = self.other.take() else { return };
        swap_fields!(
            self, other, pane_id, current_path, items, selected_index, selection, anchor, last_cursor, pending_reload, loading,
            restore_selection, last_item_rects, dnd_view, pane_rect, error_message, back_history, forward_history, search_query,
            search_root, search, search_unconfirmed, show_search, type_filter, view_mode, sort_by, sort_order, is_editing_path,
            path_input, motion, scrolled, landing, visible_rows, grid_cols, scroll_to_selected, drag_select, last_rubberband,
        );
        self.other = Some(other);
    }

    /// Runs `f` with the other side in place of the one in use. `None` without a split.
    pub(super) fn with_other<R>(&mut self, f: impl FnOnce(&mut Self) -> R) -> Option<R> {
        self.other.as_ref()?;
        self.swap_panes();
        self.on_other = !self.on_other;
        let result = f(self);
        self.on_other = !self.on_other;
        self.swap_panes();
        Some(result)
    }

    pub(super) fn is_split(&self) -> bool {
        self.other.is_some()
    }

    /// The folder of the other side, when files can be put there.
    pub(super) fn other_folder(&self) -> Option<PathBuf> {
        let other = self.other.as_ref()?;
        (other.search_query.trim().is_empty() && !is_virtual(&other.current_path) && !trash::contains(&other.current_path)).then(|| other.current_path.clone())
    }

    /// Split the view, with the new side on the right and in use, or close the side not in use.
    pub(super) fn toggle_split(&mut self) {
        if self.picking() {
            return;
        }
        if self.other.take().is_some() {
            self.focus_right = false;
            self.resync_watch();
            return;
        }
        self.open_split();
        self.focus_other();
    }

    fn open_split(&mut self) {
        let pane_id = self.next_tab_id;
        self.next_tab_id += 1;
        // The same folder is listed already; results of a search are not, so the folder is read then
        let searching = !self.search_query.trim().is_empty();
        self.other = Some(Box::new(Pane {
            pane_id,
            current_path: self.current_path.clone(),
            items: if searching { Vec::new() } else { self.items.clone() },
            selected_index: None,
            selection: BTreeSet::new(),
            anchor: None,
            last_cursor: None,
            pending_reload: None,
            loading: searching,
            restore_selection: None,
            last_item_rects: Vec::new(),
            dnd_view: egui::Rect::NOTHING,
            pane_rect: egui::Rect::NOTHING,
            error_message: if searching { None } else { self.error_message.clone() },
            back_history: Vec::new(),
            forward_history: Vec::new(),
            search_query: String::new(),
            search_root: None,
            search: Search::new(),
            search_unconfirmed: HashSet::new(),
            show_search: false,
            type_filter: if searching { TypeFilter::All } else { self.type_filter },
            view_mode: self.view_mode,
            sort_by: self.sort_by,
            sort_order: self.sort_order,
            is_editing_path: false,
            path_input: Self::path_text(&self.current_path),
            motion: listing_motion::ListingMotion::default(),
            scrolled: 0.0,
            landing: None,
            visible_rows: 0..0,
            grid_cols: 1,
            scroll_to_selected: false,
            drag_select: None,
            last_rubberband: None,
            listed_with: (self.show_hidden, self.folders_first),
        }));
        self.focus_right = false;
        if searching || self.pending_reload.is_some() {
            self.with_other(|app| app.reload_items_later());
        }
        self.resync_watch();
    }

    /// Show `folder` on the other side, splitting the view first if it is not split.
    pub(super) fn open_on_other_side(&mut self, folder: PathBuf) {
        if self.picking() {
            return;
        }
        if !self.is_split() {
            self.open_split();
        }
        // A server that is not connected answers later, in the side that is in use by then
        if Self::server_target(&folder).is_some() {
            self.focus_other();
            self.navigate_to(folder);
        } else {
            self.with_other(|app| app.navigate_to(folder));
            self.resync_watch();
        }
    }

    /// Work in the other side from here on.
    pub(super) fn focus_other(&mut self) {
        if !self.is_split() {
            return;
        }
        self.drag_select = None;
        self.is_editing_path = false;
        self.swap_panes();
        self.focus_right = !self.focus_right;
        if !is_virtual(&self.current_path) {
            self.settings.last_dir = Some(self.current_path.clone());
            let here = self.current_path.clone();
            self.plugins.directory_changed(&here);
        }
    }

    /// Close the side in use; the other one takes the whole view.
    fn close_side(&mut self) {
        self.focus_other();
        self.other = None;
        self.focus_right = false;
        self.resync_watch();
    }

    /// Copy or move the selection into the folder of the other side.
    pub(super) fn send_across(&mut self, op: TransferOp, items: Vec<PathBuf>) {
        if items.is_empty() || self.picking() {
            return;
        }
        if !self.is_split() {
            return self.set_toast(tr("Split the view first (F3)"));
        }
        match self.other_folder() {
            None => self.set_toast(tr("Files can't be put there")),
            Some(dest) if items.iter().all(|i| i.parent() == Some(dest.as_path())) => self.set_toast(tr("Both sides show the same folder")),
            Some(dest) => self.transfer(op, items, dest),
        }
    }

    /// First thing in a frame: a press in the other side puts it in use, so whatever handles the
    /// press finds it so; and what the other side is waiting for is taken in.
    pub(super) fn tick_split(&mut self, ctx: &egui::Context) {
        let Some(other) = &self.other else { return };
        let blocked = self.dialog.is_some() || self.menu.is_some() || self.jobs_popover || self.command_bar.open || self.show_settings;
        let pressed = ctx.input(|i| i.pointer.any_pressed().then(|| i.pointer.latest_pos()).flatten());
        if !blocked
            && let Some(pos) = pressed
            && other.pane_rect.contains(pos)
            && ctx.layer_id_at(pos).is_none_or(|layer| layer.order == egui::Order::Background)
        {
            self.focus_other();
        }
        let made_with = (self.show_hidden, self.folders_first);
        let outdated = self.other.as_mut().is_some_and(|o| std::mem::replace(&mut o.listed_with, made_with) != made_with);
        let waiting = self.with_other(|app| {
            if outdated && app.search_query.trim().is_empty() {
                app.reread_items();
            }
            app.poll_search();
            app.poll_reload()
        });
        if waiting == Some(true) {
            ctx.request_repaint_after(std::time::Duration::from_millis(30));
        }
    }

    pub(super) fn park_split(&mut self) -> Option<ParkedPane> {
        let pane = self.other.take()?;
        Some(ParkedPane { pane, focus_right: std::mem::take(&mut self.focus_right) })
    }

    /// The split of a tab that comes back. Nothing followed its other folder meanwhile, so it is read again.
    pub(super) fn unpark_split(&mut self, parked: Option<ParkedPane>) {
        let Some(ParkedPane { pane, focus_right }) = parked else { return };
        self.other = Some(pane);
        self.focus_right = focus_right;
        self.with_other(|app| {
            if app.search_query.trim().is_empty() {
                app.keep_selection_through_reload();
                app.reload_items_later();
            }
        });
        self.resync_watch();
    }

    /// The listing, or both of them side by side.
    pub(super) fn render_panes(&mut self, ui: &mut egui::Ui) {
        let area = ui.available_rect_before_wrap();
        if !self.is_split() || area.width() < SPLIT_MIN {
            if let Some(other) = &mut self.other {
                (other.pane_rect, other.dnd_view) = (egui::Rect::NOTHING, egui::Rect::NOTHING);
                other.last_item_rects.clear();
            }
            self.render_side(ui, area, false);
            return;
        }
        let middle = area.left() + HANDLE / 2.0 + (area.width() - HANDLE) * self.split_share;
        let handle = egui::Rect::from_x_y_ranges(middle - HANDLE / 2.0..=middle + HANDLE / 2.0, area.y_range());
        let left = egui::Rect::from_min_max(area.min, handle.left_bottom());
        let right = egui::Rect::from_min_max(handle.right_top(), area.max);
        let (here, there) = if self.focus_right { (right, left) } else { (left, right) };
        self.with_other(|app| app.render_side(ui, there, true));
        let close = self.render_side(ui, here, true);

        let grip = ui.interact(handle, ui.make_persistent_id("split_handle"), egui::Sense::click_and_drag());
        let over = material::animate(ui.ctx(), grip.id.with("hover"), grip.hovered() || grip.dragged());
        let line = egui::Rect::from_center_size(handle.center(), egui::vec2(1.0 + over, handle.height() - 12.0));
        ui.painter().rect_filled(line, 1.0, material::lerp_color(self.theme.with_alpha(self.theme.text, material::ALPHA_DIVIDER), self.theme.mauve, over));
        if grip.hovered() || grip.dragged() {
            ui.ctx().set_cursor_icon(egui::CursorIcon::ResizeHorizontal);
        }
        if grip.dragged() && let Some(pos) = grip.interact_pointer_pos() {
            self.split_share = ((pos.x - area.left()) / area.width()).clamp(0.2, 0.8);
        }
        if grip.double_clicked() {
            self.split_share = 0.5;
        }
        if close {
            self.close_side();
        }
    }

    /// One side: its header, when there are two, and its listing. True when its close button was clicked.
    fn render_side(&mut self, ui: &mut egui::Ui, rect: egui::Rect, headed: bool) -> bool {
        self.pane_rect = rect;
        let idle = self.on_other;
        let mut close = false;
        ui.scope_builder(egui::UiBuilder::new().max_rect(rect).id_salt(("pane", self.pane_id)), |ui| {
            ui.set_clip_rect(ui.clip_rect().intersect(rect));
            if headed {
                let lit = material::animate(ui.ctx(), egui::Id::unique("pane_lit").with(self.pane_id), !idle);
                ui.multiply_opacity(IDLE + (1.0 - IDLE) * lit);
                close = self.pane_header(ui, lit);
            }
            self.render_listing(ui);
        });
        close
    }

    fn pane_header(&mut self, ui: &mut egui::Ui, lit: f32) -> bool {
        let theme = self.theme;
        let (row, _) = ui.allocate_exact_size(egui::vec2(ui.available_width(), HEADER), egui::Sense::hover());
        let bar = row.with_max_y(row.bottom() - 4.0);
        ui.painter().rect_filled(material::snap(ui.painter(), bar), material::pill(bar), theme.tint((material::ALPHA_SEL_BG as f32 * lit) as u8));
        let color = material::lerp_color(theme.subtext1, theme.text, lit);
        let searching = !self.search_query.trim().is_empty();
        let icon = if searching { icons::SEARCH } else if self.in_bookmarks() { icons::HEART } else if self.in_recent() { icons::RECENT } else if self.in_trash() { icons::TRASH } else { icons::FOLDER };
        material::paint_icon(ui.painter(), egui::pos2(bar.left() + 18.0, bar.center().y), icon, material::ICON_SM, material::lerp_color(theme.subtext1, theme.mauve, lit));
        let button = egui::Rect::from_center_size(egui::pos2(bar.right() - 16.0, bar.center().y), egui::Vec2::splat(24.0));
        material::paint_label(ui, bar.left() + 34.0, bar.center().y, &self.location_name(), material::FONT_CAPTION, color, (button.left() - bar.left() - 42.0).max(12.0));
        ui.scope_builder(egui::UiBuilder::new().max_rect(button), |ui| {
            material::filled_icon_button(ui, "pane_close", icons::CLOSE, &theme, 22.0, tr("Close this side"), None).clicked()
        })
        .inner
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Desk(PathBuf);
    impl Drop for Desk {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    fn desk(name: &str) -> (Desk, EclipseApp, egui::Context) {
        let base = std::env::temp_dir().join(format!("eclipse_split_{name}_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&base);
        for dir in ["one/sub", "two"] {
            std::fs::create_dir_all(base.join(dir)).unwrap();
        }
        for file in ["one/a.txt", "one/b.txt", "two/c.txt"] {
            std::fs::write(base.join(file), file).unwrap();
        }
        let base = base.canonicalize().unwrap();
        let ctx = egui::Context::default();
        crate::ui::fonts::install(&ctx, None);
        let app = EclipseApp::new(base.join("one"), SerpantinumTheme::default(), Settings::default(), &ctx);
        (Desk(base), app, ctx)
    }

    fn names(app: &EclipseApp) -> Vec<String> {
        app.items.iter().map(|i| i.name.clone()).collect()
    }

    fn settle(app: &mut EclipseApp) {
        for _ in 0..300 {
            app.poll_jobs();
            let waiting = app.poll_reload() | app.with_other(|a| a.poll_reload()).unwrap_or(false);
            if !app.engine.running() && !waiting {
                break;
            }
            std::thread::sleep(std::time::Duration::from_millis(10));
        }
    }

    #[test]
    fn each_side_keeps_its_folder_history_and_selection() {
        let (desk, mut app, _ctx) = desk("sides");
        app.selection = BTreeSet::from([1]);
        app.toggle_split();
        assert!(app.is_split() && app.focus_right && app.selection.is_empty(), "the new side is on the right and in use");
        app.navigate_to(desk.0.join("two"));
        assert_eq!(names(&app), ["c.txt"]);
        app.focus_other();
        assert_eq!(app.current_path, desk.0.join("one"));
        assert_eq!(app.selection, BTreeSet::from([1]));
        assert!(app.back_history.is_empty() && !app.focus_right);
        assert_eq!(app.other_folder(), Some(desk.0.join("two")));
        app.toggle_split();
        assert!(!app.is_split() && app.current_path == desk.0.join("one"), "the side in use stays");
    }

    #[test]
    fn a_split_belongs_to_its_tab() {
        let (desk, mut app, ctx) = desk("tabs");
        app.open_on_other_side(desk.0.join("two"));
        assert_eq!(app.current_path, desk.0.join("one"), "the side in use stays in use");
        app.new_tab(desk.0.join("one/sub"));
        assert!(!app.is_split());
        // Changed while the tab was away
        std::fs::write(desk.0.join("two/late.txt"), "").unwrap();
        app.switch_tab(0);
        assert_eq!(app.other_folder(), Some(desk.0.join("two")));
        settle(&mut app);
        assert_eq!(app.with_other(|a| names(a)).unwrap(), ["c.txt", "late.txt"]);
        app.close_tab(&ctx, 0);
        assert!(!app.is_split() && app.current_path == desk.0.join("one/sub"));
    }

    #[test]
    fn files_go_across_and_never_onto_themselves() {
        let (desk, mut app, _ctx) = desk("across");
        let one = desk.0.join("one");
        app.send_across(TransferOp::Move, vec![one.join("a.txt")]);
        assert!(one.join("a.txt").exists() && !app.engine.running(), "nothing to send to without a split");
        app.toggle_split();
        app.send_across(TransferOp::Copy, vec![one.join("a.txt")]);
        assert!(!app.engine.running(), "both sides show the same folder");
        app.focus_other();
        app.open_on_other_side(desk.0.join("two"));
        app.send_across(TransferOp::Copy, vec![one.join("a.txt")]);
        settle(&mut app);
        app.send_across(TransferOp::Move, vec![one.join("b.txt")]);
        settle(&mut app);
        assert!(one.join("a.txt").exists() && desk.0.join("two/a.txt").exists());
        assert!(!one.join("b.txt").exists() && desk.0.join("two/b.txt").exists());
        app.undo();
        settle(&mut app);
        assert!(one.join("b.txt").exists() && !desk.0.join("two/b.txt").exists());
    }

    #[test]
    fn both_sides_follow_the_disk() {
        let (desk, mut app, ctx) = desk("watch");
        app.open_on_other_side(desk.0.join("two"));
        std::fs::write(desk.0.join("one/new.txt"), "").unwrap();
        std::fs::write(desk.0.join("two/new.txt"), "").unwrap();
        std::fs::remove_file(desk.0.join("two/c.txt")).unwrap();
        for _ in 0..200 {
            app.poll_watch(&ctx);
            if names(&app).contains(&"new.txt".to_owned()) && app.with_other(|a| names(a)).unwrap() == ["new.txt"] {
                return;
            }
            std::thread::sleep(std::time::Duration::from_millis(10));
        }
        panic!("{:?} {:?}", names(&app), app.with_other(|a| names(a)));
    }

    /// A press in the other side puts it in use, and the same click already selects there.
    #[test]
    fn one_click_reaches_the_other_side() {
        let (desk, mut app, ctx) = desk("click");
        app.view_mode = ViewMode::List;
        app.open_on_other_side(desk.0.join("two"));
        app.with_other(|a| a.view_mode = ViewMode::List);
        let mut time = 0.0;
        let mut frame = |app: &mut EclipseApp, events: Vec<egui::Event>| {
            time += 0.05;
            let raw = egui::RawInput {
                screen_rect: Some(egui::Rect::from_min_size(egui::Pos2::ZERO, egui::vec2(900.0, 500.0))),
                time: Some(time),
                events,
                ..Default::default()
            };
            let mut out = ctx.run_ui(raw, |ui| {
                app.tick_split(&ui.ctx().clone());
                app.render_panes(ui);
            });
            out.textures_delta.clear();
        };
        for _ in 0..20 {
            frame(&mut app, Vec::new());
        }
        let there = app.other.as_ref().unwrap();
        assert!(there.pane_rect.left() > app.pane_rect.right());
        let pos = there.last_item_rects[0].1.left_center() + egui::vec2(60.0, 0.0);
        let button = |pressed| egui::Event::PointerButton { pos, button: egui::PointerButton::Primary, pressed, modifiers: egui::Modifiers::NONE };
        frame(&mut app, vec![egui::Event::PointerMoved(pos)]);
        frame(&mut app, vec![button(true)]);
        frame(&mut app, vec![button(false)]);
        frame(&mut app, Vec::new());
        assert_eq!(app.current_path, desk.0.join("two"));
        assert_eq!(app.selected_paths(), [desk.0.join("two/c.txt")]);
        // A file of this side dragged over the other one lands in its folder
        let target = app.other.as_ref().unwrap().pane_rect.center_bottom() - egui::vec2(0.0, 20.0);
        assert_eq!(app.drop_target(target, &[desk.0.join("two/c.txt")]).map(|t| t.0), Some(desk.0.join("one")));
        let onto = app.other.as_ref().unwrap().last_item_rects[0].1.center();
        assert_eq!(app.drop_target(onto, &[desk.0.join("two/c.txt")]).map(|t| t.0), Some(desk.0.join("one/sub")));
    }
}
