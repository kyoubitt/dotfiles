//! Browser-style tabs. The tab being shown lives in the `EclipseApp` fields everything else already
//! reads; the others are parked in `TabSlot::saved` and swapped in when picked.
use super::*;
use crate::fs::search::Search;

/// Tabs held in place after one was closed under the pointer, so the next one's × is right there.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Hold {
    /// Where the right edge of the tab at `at` has to be.
    right: f32,
    at: usize,
    width: f32,
    /// How many tabs there are; another number means something else opened or closed one.
    count: usize,
    active: bool,
}

/// The + kept under the pointer after a click on it: the tabs share the room left of it until the
/// pointer leaves them.
#[derive(Clone, Copy, Debug, PartialEq)]
struct PlusHold {
    /// Where the tabs have to end.
    right: f32,
    /// The narrowest a tab may get meanwhile.
    min: f32,
    count: usize,
    active: bool,
}

impl Hold {
    /// How far the strip is scrolled, or else how much wider the held tab gets, for its right edge
    /// to stay put. `natural` is that edge without any scrolling.
    fn settle(&self, natural: f32) -> (f32, f32) {
        ((natural - self.right).max(0.0), (self.right - natural).max(0.0))
    }
}

/// Everything that belongs to one tab: where it is, what is selected, its history and its search.
pub(super) struct TabState {
    current_path: PathBuf,
    selection: Vec<PathBuf>,
    focus: Option<PathBuf>,
    back_history: Vec<PathBuf>,
    forward_history: Vec<PathBuf>,
    search_query: String,
    pub(super) type_filter: TypeFilter,
    pub(super) sort_by: SortBy,
    pub(super) sort_order: SortOrder,
    /// The folder as it was listed, kept up to date by the folder monitor while the tab is parked,
    /// so switching back shows it at once. `None` for search results, Recent and a folder not read yet.
    pub(super) items: Option<Vec<FileItem>>,
    /// The listing may have missed changes (events were lost, a read was under way): read it again on return.
    pub(super) stale: bool,
    /// The settings the listing was made with; if they changed meanwhile it is read again.
    show_hidden: bool,
    folders_first: bool,
    pane_id: u64,
}

impl TabState {
    fn fresh(path: PathBuf, sort_by: SortBy, sort_order: SortOrder, pane_id: u64) -> Self {
        Self {
            current_path: path,
            selection: Vec::new(),
            focus: None,
            back_history: Vec::new(),
            forward_history: Vec::new(),
            search_query: String::new(),
            type_filter: TypeFilter::All,
            sort_by,
            sort_order,
            items: None,
            stale: false,
            show_hidden: false,
            folders_first: true,
            pane_id,
        }
    }

    /// Its folder was removed: the tab shows `folder` instead and reads it when it comes back.
    pub(super) fn set_folder(&mut self, folder: PathBuf) {
        self.current_path = folder;
        self.items = None;
        self.selection.clear();
        self.focus = None;
    }

    /// The folder this parked tab keeps an up-to-date listing of, if it does.
    pub(super) fn watched(&self) -> Option<&Path> {
        self.items.as_ref().map(|_| self.current_path.as_path())
    }
}

pub(super) struct TabSlot {
    pub id: u64,
    /// `None` for the tab on screen, whose state is in the app itself.
    pub(super) saved: Option<TabState>,
    /// The other side of its split, while it is not on screen.
    other: Option<split::ParkedPane>,
    /// The folder it was pinned with, and comes back with.
    pinned: Option<PathBuf>,
}

/// A closed tab, as "Reopen closed tab" brings it back.
pub(super) struct ClosedTab {
    index: usize,
    state: TabState,
    pinned: Option<PathBuf>,
}

impl TabSlot {
    pub fn live(id: u64) -> Self {
        Self { id, saved: None, other: None, pinned: None }
    }
}

/// Narrowest and widest a tab gets.
const TAB_MIN_W: f32 = 96.0;
/// While the + is held in place: an icon and the ×.
const TAB_HELD_W: f32 = 58.0;
const TAB_MAX_W: f32 = 240.0;
const TAB_PINNED_W: f32 = 46.0;
const TAB_GAP: f32 = 4.0;
const TAB_BAR_HEIGHT: f32 = 42.0;
const TAB_HEIGHT: f32 = 32.0;
/// How many closed tabs "Reopen closed tab" remembers.
const CLOSED_TABS_KEPT: usize = 20;

impl TabState {
    fn with_items(mut self, items: Option<Vec<FileItem>>) -> Self {
        self.items = items;
        self
    }
}

impl EclipseApp {
    /// Put the tab on screen away in its slot so another can take its place.
    fn park_tab(&mut self) {
        let other = self.park_split();
        let state = self.take_tab_state();
        let slot = &mut self.tabs[self.active_tab];
        (slot.saved, slot.other) = (Some(state), other);
    }

    /// Everything about the tab on screen that its slot keeps.
    fn take_tab_state(&mut self) -> TabState {
        self.search.cancel();
        // A listing that is still being read is nothing to keep; one that is being read again may miss what that read finds
        let keep = self.search_query.trim().is_empty() && !self.in_recent() && !self.loading;
        let stale = self.pending_reload.take().is_some();
        TabState {
            show_hidden: self.show_hidden,
            folders_first: self.folders_first,
            pane_id: self.pane_id,
            stale,
            items: None,
            current_path: self.current_path.clone(),
            selection: self.selected_paths(),
            focus: self.selected_index.and_then(|i| self.items.get(i)).map(|i| i.path.clone()),
            back_history: std::mem::take(&mut self.back_history),
            forward_history: std::mem::take(&mut self.forward_history),
            search_query: std::mem::take(&mut self.search_query),
            type_filter: self.type_filter,
            sort_by: self.sort_by,
            sort_order: self.sort_order,
        }
        .with_items(keep.then(|| std::mem::take(&mut self.items)))
    }

    /// Show a parked tab: its listing is shown as it is (the monitor kept it current) and read again
    /// in the background only if it may have missed something. A tab with no listing is read now.
    fn put_tab_state(&mut self, state: TabState) {
        self.landing = None;
        self.pane_id = state.pane_id;
        self.current_path = state.current_path;
        self.back_history = state.back_history;
        self.forward_history = state.forward_history;
        self.search_query = state.search_query;
        self.type_filter = state.type_filter;
        self.sort_by = state.sort_by;
        self.sort_order = state.sort_order;
        self.search = Search::new();
        self.path_input = Self::path_text(&self.current_path);
        self.is_editing_path = false;
        self.show_search = !self.search_query.trim().is_empty();
        self.drag_select = None;
        self.last_rubberband = None;
        self.selected_index = None;
        self.selection.clear();
        self.items.clear();
        self.pending_reload = None;
        self.loading = false;
        self.restore_selection = Some((state.selection, state.focus, true));
        if !self.search_query.trim().is_empty() {
            self.restart_search = true;
            self.restore_selection = None;
            self.resync_watch();
        } else if self.in_recent() {
            self.reload_items();
        } else if let Some(items) = state.items {
            self.resync_watch();
            self.show_listing(Ok(items));
            if state.stale || state.show_hidden != self.show_hidden || state.folders_first != self.folders_first {
                self.keep_selection_through_reload();
                self.reload_items_later();
            }
        } else {
            self.open_listing();
        }
        if !self.in_recent() {
            self.settings.last_dir = Some(self.current_path.clone());
        }
    }

    pub(super) fn switch_tab(&mut self, to: usize) {
        if to >= self.tabs.len() || to == self.active_tab {
            return;
        }
        self.motion.go(if to > self.active_tab { 1.0 } else { -1.0 });
        self.park_tab();
        self.active_tab = to;
        if let Some(state) = self.tabs[to].saved.take() {
            self.put_tab_state(state);
        }
        let other = self.tabs[to].other.take();
        self.unpark_split(other);
    }

    /// The folder of the other side of a split, or of the other tab when exactly two are open.
    pub(super) fn other_tab_folders(&self) -> Vec<PathBuf> {
        if self.is_split() {
            return self.other_folder().into_iter().collect();
        }
        if self.tabs.len() != 2 {
            return Vec::new();
        }
        let other = &self.tabs[1 - self.active_tab];
        other.saved.as_ref().map(|s| s.current_path.clone()).filter(|p| !is_virtual(p) && p.is_dir()).into_iter().collect()
    }

    /// The folder of every tab in order, and the index of the one on screen. Places that are not
    /// folders (Recent, Bookmarks) are left out, since they can't be opened at startup, and so are
    /// pinned tabs, which come back by themselves.
    pub(super) fn session(&self) -> (Vec<PathBuf>, usize) {
        let mut paths = Vec::new();
        let mut active = 0;
        for (idx, slot) in self.tabs.iter().enumerate() {
            let path = slot.saved.as_ref().map_or(&self.current_path, |s| &s.current_path);
            if slot.pinned.is_some() || is_virtual(path) || path.as_os_str().is_empty() {
                continue;
            }
            if idx == self.active_tab {
                active = paths.len();
            }
            paths.push(path.clone());
        }
        (paths, active)
    }

    /// Open the rest of a saved session beside the first tab, which already shows `paths[0]`, and
    /// show the tab that was active. `Settings::restorable_session` gives the arguments.
    pub fn restore_tabs(&mut self, paths: &[PathBuf], active: usize) {
        for path in paths.iter().skip(1) {
            self.open_tab(path.clone(), false);
        }
        self.switch_tab(active);
    }

    /// Open the tabs of a saved session after the first tab, which shows a folder the launch asked for.
    pub fn add_session_tabs(&mut self, paths: &[PathBuf]) {
        for path in paths {
            self.open_tab(path.clone(), false);
        }
        self.switch_tab(0);
    }

    /// Bring back the tab that was closed last.
    pub(super) fn reopen_tab(&mut self) {
        while let Some(ClosedTab { index, state, pinned }) = self.closed_tabs.pop() {
            if !state.current_path.is_dir() {
                continue;
            }
            self.park_tab();
            let id = self.next_tab_id;
            self.next_tab_id += 1;
            let kept = self.pinned_count();
            let at = if pinned.is_some() { index.min(kept) } else { index.clamp(kept, self.tabs.len()) };
            self.tabs.insert(at, TabSlot { pinned: pinned.clone(), ..TabSlot::live(id) });
            if let Some(folder) = pinned {
                self.remember_pin(folder);
            }
            self.active_tab = at;
            recent::record(&state.current_path);
            self.put_tab_state(state);
            self.tab_enter = Some(id);
            return;
        }
        self.set_toast(tr("No closed tab to reopen"));
    }

    /// Open `path` in a new tab next to the current one and show it.
    pub(super) fn new_tab(&mut self, path: PathBuf) {
        if let Some((address, password)) = Self::server_target(&path) {
            self.open_address(address, password, super::OpenIn::NewTab);
            return;
        }
        self.open_tab(path, true);
    }

    /// `new_tab`, with the choice of listing the folder in Recent; a restored session is not a visit.
    fn open_tab(&mut self, path: PathBuf, record: bool) {
        let path = if is_virtual(&path) { path } else { path.canonicalize().unwrap_or(path) };
        self.park_tab();
        let id = self.next_tab_id;
        self.next_tab_id += 1;
        let at = (self.active_tab + 1).max(self.pinned_count());
        self.tabs.insert(at, TabSlot::live(id));
        self.active_tab = at;
        if record && !path.as_os_str().is_empty() && !is_virtual(&path) {
            recent::record(&path);
        }
        self.put_tab_state(TabState::fresh(path, self.sort_by, self.sort_order, id));
        self.tab_enter = Some(id);
    }

    /// Close a tab; closing the last one closes the window.
    pub(super) fn close_tab(&mut self, ctx: &egui::Context, idx: usize) {
        if idx >= self.tabs.len() {
            return;
        }
        if self.tabs.len() == 1 {
            ctx.send_viewport_cmd(egui::ViewportCommand::Close);
            return;
        }
        // The tab on screen has no parked state; its fields are about to be replaced by a neighbour's
        let closing = if idx == self.active_tab { Some(self.take_tab_state()) } else { self.tabs[idx].saved.take() };
        if let Some(mut closing) = closing.filter(|s| !is_virtual(&s.current_path)) {
            // Nothing watches a closed tab, so what it listed goes stale
            closing.items = None;
            self.closed_tabs.push(ClosedTab { index: idx, state: closing, pinned: self.tabs[idx].pinned.clone() });
            if self.closed_tabs.len() > CLOSED_TABS_KEPT {
                self.closed_tabs.remove(0);
            }
        }
        if let Some(folder) = self.tabs[idx].pinned.take() {
            self.settings.pinned_tabs.retain(|p| *p != folder);
        }
        if idx == self.active_tab {
            // Show the neighbour that takes its place
            let next = if idx + 1 < self.tabs.len() { idx + 1 } else { idx - 1 };
            let state = self.tabs[next].saved.take();
            let other = self.tabs[next].other.take();
            self.park_split();
            self.search.cancel();
            self.tabs.remove(idx);
            self.active_tab = if next > idx { next - 1 } else { next };
            if let Some(state) = state {
                self.put_tab_state(state);
            }
            self.unpark_split(other);
        } else {
            self.tabs.remove(idx);
            if idx < self.active_tab {
                self.active_tab -= 1;
            }
            self.resync_watch();
        }
    }

    pub(super) fn cycle_tab(&mut self, delta: isize) {
        let n = self.tabs.len() as isize;
        if n > 1 {
            self.switch_tab((self.active_tab as isize + delta).rem_euclid(n) as usize);
        }
    }

    /// Move a tab among its own kind: pinned ones stay before the others.
    fn move_tab(&mut self, from: usize, to: usize) {
        if from >= self.tabs.len() {
            return;
        }
        let kept = self.pinned_count();
        let to = if self.tabs[from].pinned.is_some() { to.min(kept - 1) } else { to.clamp(kept, self.tabs.len() - 1) };
        self.shift_tab(from, to);
        self.order_pins();
    }

    fn shift_tab(&mut self, from: usize, to: usize) {
        if from == to {
            return;
        }
        let slot = self.tabs.remove(from);
        self.tabs.insert(to, slot);
        if self.active_tab == from {
            self.active_tab = to;
        } else if from < self.active_tab && to >= self.active_tab {
            self.active_tab -= 1;
        } else if from > self.active_tab && to <= self.active_tab {
            self.active_tab += 1;
        }
    }

    /// How many tabs are pinned; they stand before all others.
    fn pinned_count(&self) -> usize {
        self.tabs.iter().filter(|t| t.pinned.is_some()).count()
    }

    fn remember_pin(&mut self, folder: PathBuf) {
        if !self.settings.pinned_tabs.contains(&folder) {
            self.settings.pinned_tabs.push(folder);
        }
        self.order_pins();
    }

    /// Keep the saved pins in the order they stand here. One whose folder is not there now, or that
    /// another window pinned, keeps its place.
    fn order_pins(&mut self) {
        let mut here: Vec<PathBuf> = Vec::new();
        for folder in self.tabs.iter().filter_map(|t| t.pinned.as_ref()) {
            if !here.contains(folder) {
                here.push(folder.clone());
            }
        }
        here.retain(|p| self.settings.pinned_tabs.contains(p));
        let mut next = here.clone().into_iter();
        for saved in self.settings.pinned_tabs.iter_mut().filter(|p| here.contains(p)) {
            if let Some(folder) = next.next() {
                *saved = folder;
            }
        }
    }

    /// Pin a tab with the folder it shows, or let it go again.
    pub(super) fn toggle_tab_pin(&mut self, id: u64) {
        let Some(idx) = self.tab_index(id) else { return };
        let kept = self.pinned_count();
        if let Some(folder) = self.tabs[idx].pinned.take() {
            self.settings.pinned_tabs.retain(|p| *p != folder);
            self.shift_tab(idx, kept - 1);
        } else {
            let folder = self.tabs[idx].saved.as_ref().map_or(&self.current_path, |s| &s.current_path).clone();
            self.tabs[idx].pinned = Some(folder.clone());
            self.shift_tab(idx, kept);
            self.remember_pin(folder);
        }
        self.persist_settings();
    }

    /// Bring back the pinned tabs, before the ones a window opens with. A tab that shows a pinned
    /// folder already becomes that pin; the others are read when they are first shown.
    pub fn restore_pinned(&mut self) {
        for folder in self.settings.pinned_tabs.clone() {
            let shows = |app: &Self, idx: usize| app.tabs[idx].saved.as_ref().map_or(&app.current_path, |s| &s.current_path) == &folder;
            let at = self.pinned_count();
            if let Some(idx) = (at..self.tabs.len()).find(|&idx| shows(self, idx)) {
                self.tabs[idx].pinned = Some(folder);
                self.shift_tab(idx, at);
            } else if is_virtual(&folder) || folder.is_dir() {
                let id = self.next_tab_id;
                self.next_tab_id += 1;
                let state = TabState::fresh(folder.clone(), self.sort_by, self.sort_order, id);
                self.tabs.insert(at, TabSlot { id, saved: Some(state), other: None, pinned: Some(folder) });
                self.active_tab += usize::from(at <= self.active_tab);
            }
        }
    }

    /// Name and icon a tab shows: the folder, or the kind of place when it is not one.
    pub(super) fn tab_label(&self, idx: usize) -> (&'static str, String) {
        let (path, query) = match &self.tabs[idx].saved {
            Some(s) => (&s.current_path, s.search_query.as_str()),
            None => (&self.current_path, self.search_query.as_str()),
        };
        if !query.trim().is_empty() {
            (icons::SEARCH, tr("Search").to_owned())
        } else if path.as_os_str() == BOOKMARKS_PATH {
            (icons::HEART, tr("Favourites").to_owned())
        } else if path.as_os_str() == RECENT_PATH {
            (icons::RECENT, tr("Recent").to_owned())
        } else if trash::is_trash_folder(path) {
            (icons::TRASH, tr("Trash").to_owned())
        } else if Some(path.as_path()) == crate::home::home_dir().and_then(|h| h.canonicalize().ok()).as_deref() {
            (icons::HOME, tr("Home").to_owned())
        } else if let Some(mount) = crate::fs::network::mount_of(path).filter(|m| m.local == *path) {
            (icons::SERVER_NETWORK, self.server_label(&mount))
        } else {
            (icons::FOLDER, path.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_else(|| tr("Computer").to_owned()))
        }
    }

    /// A new tab starts at home, as in Windows' Explorer.
    pub(super) fn new_home_tab(&mut self) {
        let home = crate::home::home_dir().filter(|h| h.is_dir()).unwrap_or_else(|| self.current_path.clone());
        self.new_tab(home);
    }

    pub(super) fn tab_index(&self, id: u64) -> Option<usize> {
        self.tabs.iter().position(|t| t.id == id)
    }

    pub(super) fn duplicate_tab(&mut self, id: u64) {
        if let Some(idx) = self.tab_index(id) {
            self.switch_tab(idx);
            self.new_tab(self.current_path.clone());
        }
    }

    /// Close the tabs right of the one with this id, and with `left` those before it too. Pinned ones stay.
    pub(super) fn close_tabs_beside(&mut self, ctx: &egui::Context, id: u64, left: bool) {
        let Some(idx) = self.tab_index(id) else { return };
        if left || self.active_tab > idx {
            self.switch_tab(idx);
        }
        for other in (0..self.tabs.len()).rev() {
            if self.tabs[other].pinned.is_none() && (other > idx || left && other < idx) {
                self.close_tab(ctx, other);
            }
        }
    }

    pub(super) fn tab_menu(&self, id: u64) -> Vec<Vec<MenuEntry>> {
        let Some(idx) = self.tab_index(id) else { return Vec::new() };
        let mut open = vec![(icons::NEW_TAB, tr("New tab"), MenuAction::NewTab), (icons::COPY, tr("Duplicate tab"), MenuAction::DuplicateTab(id))];
        if !self.closed_tabs.is_empty() {
            open.push((icons::UNDO, tr("Reopen closed tab"), MenuAction::ReopenTab));
        }
        if !self.picking() {
            let (icon, label) = if self.tabs[idx].pinned.is_some() { (icons::PIN_OFF, tr("Unpin tab")) } else { (icons::PIN, tr("Pin tab")) };
            open.push((icon, label, MenuAction::PinTab(id)));
        }
        let loose = |mut others: std::ops::Range<usize>| others.any(|i| i != idx && self.tabs[i].pinned.is_none());
        let mut close = vec![(icons::CLOSE, tr("Close tab"), MenuAction::CloseTab(id))];
        if loose(0..self.tabs.len()) {
            close.push((icons::CLOSE, tr("Close other tabs"), MenuAction::CloseOtherTabs(id)));
        }
        if loose(idx + 1..self.tabs.len()) {
            close.push((icons::CLOSE, tr("Close tabs to the right"), MenuAction::CloseTabsRight(id)));
        }
        vec![open, close]
    }

    /// The tabs along the top of the window, with the new tab button after the last one and the
    /// window's close button at the end. The empty part moves the window. The file dialog has no
    /// tabs, so it only shows the strip when it was given several.
    pub(super) fn render_tab_bar(&mut self, ui: &mut egui::Ui) {
        let ctx = ui.ctx().clone();
        let theme = self.theme;
        let main = !self.picking();
        let t = material::animate_for(&ctx, egui::Id::unique("tab_bar_anim"), main || self.tabs.len() > 1, material::GLIDE);
        if t <= 0.001 {
            return;
        }
        super::chrome::header_strip(ui, "tab_bar", TAB_BAR_HEIGHT * t, &theme, |ui| {
            ui.set_opacity(t);
            let row = egui::Rect::from_min_size(ui.max_rect().min, egui::vec2(ui.max_rect().width(), TAB_BAR_HEIGHT));
            let blank = ui.interact(row, ui.make_persistent_id("tab_blank"), egui::Sense::click_and_drag());
            if blank.drag_started_by(egui::PointerButton::Primary) {
                ctx.send_viewport_cmd(egui::ViewportCommand::StartDrag);
            }
            if blank.double_clicked() {
                let maximized = ctx.input(|i| i.viewport().maximized.unwrap_or(false));
                ctx.send_viewport_cmd(egui::ViewportCommand::Maximized(!maximized));
            }

            let close_w = if main { material::CLOSE_BUTTON + 12.0 } else { 0.0 };
            let plus_w = TAB_HEIGHT + TAB_GAP;
            let mut strip = egui::Rect::from_min_max(row.min, egui::pos2(row.right() - close_w - plus_w, row.bottom()));
            let count = self.tabs.len();
            // Where a tab stands, and with how many, glides; its place in the window follows from that,
            // so the tabs never lag behind the window's edge
            let kept_count = self.pinned_count();
            let dragged = (0..count).find(|&i| ctx.is_being_dragged(ui.make_persistent_id(("tab", self.tabs[i].id))));
            // After a tab was closed the rest wait where they are until the pointer leaves them
            let hold_id = egui::Id::unique("tab_hold");
            let mut hold = ctx.data(|d| d.get_temp::<Hold>(hold_id));
            if let Some(h) = &mut hold {
                h.active &= h.count == count && dragged.is_none() && h.at.min(count - 1) >= kept_count && ui.rect_contains_pointer(row);
                let held = *h;
                ctx.data_mut(|d| d.insert_temp(hold_id, held));
            }
            let held = hold.filter(|h| h.active);
            // After a click on the + it stays where it is, and the tabs make room among themselves
            let plus_hold_id = egui::Id::unique("tab_plus_hold");
            let mut plus_hold = ctx.data(|d| d.get_temp::<PlusHold>(plus_hold_id));
            if let Some(h) = &mut plus_hold {
                h.active &= h.count == count && dragged.is_none() && h.right <= strip.right() + 0.5 && ui.rect_contains_pointer(row);
                let now = *h;
                ctx.data_mut(|d| d.insert_temp(plus_hold_id, now));
                if h.active {
                    material::reset_anim(&ctx, plus_hold_id.with("t"), 1.0);
                }
            }
            let plus_held = plus_hold.is_some_and(|h| h.active);
            let plus_t = material::animate_value(&ctx, plus_hold_id.with("t"), if plus_held { 1.0 } else { 0.0 }, material::GLIDE).clamp(0.0, 1.0);
            let full_right = strip.right();
            let mut min_w = TAB_MIN_W;
            if let Some(h) = plus_hold {
                strip.max.x = egui::lerp(strip.right()..=h.right.min(strip.right()), plus_t);
                min_w = egui::lerp(TAB_MIN_W..=h.min, plus_t);
            }
            if held.is_some() {
                material::reset_anim(&ctx, hold_id.with("t"), 1.0);
                material::reset_anim(&ctx, ui.make_persistent_id("tab_count"), count as f32);
                material::reset_anim(&ctx, ui.make_persistent_id("tab_kept"), kept_count as f32);
            }
            let hold_t = material::animate_value(&ctx, hold_id.with("t"), if held.is_some() { 1.0 } else { 0.0 }, material::GLIDE).clamp(0.0, 1.0);
            let among = material::animate_value(&ctx, ui.make_persistent_id("tab_count"), count as f32, material::GLIDE).max(1.0);
            let kept = material::animate_value(&ctx, ui.make_persistent_id("tab_kept"), kept_count as f32, material::GLIDE).max(0.0);
            let kept_step = TAB_PINNED_W + TAB_GAP;
            let loose = (among - kept).max(1.0);
            let width = ((strip.width() - kept * kept_step - TAB_GAP * (loose - 1.0)) / loose).clamp(min_w, TAB_MAX_W);
            let width = hold.map_or(width, |h| egui::lerp(width..=h.width, hold_t));
            let step = width + TAB_GAP;
            // How far along the strip a place in the row of tabs is, and back
            let along = |at: f32| at.min(kept) * kept_step + (at - kept).max(0.0) * step;
            let place = |x: f32| if x < kept * kept_step { x / kept_step } else { kept + (x - kept * kept_step) / step };

            // More tabs than fit: the wheel moves along them, and the tab picked comes into view
            let scroll_id = ui.make_persistent_id("tab_scroll");
            let (mut scroll, seen) = ctx.data(|d| d.get_temp::<(f32, [i32; 4])>(scroll_id)).unwrap_or_default();
            // Also when the window or the tabs change size
            let now = [self.active_tab as i32, count as i32, strip.width() as i32, width as i32];
            if held.is_none() && ui.rect_contains_pointer(row) {
                let wheel = ctx.input(|i| i.smooth_scroll_delta());
                scroll -= wheel.x + wheel.y;
            }
            if seen != now {
                let left = along(self.active_tab as f32);
                let wide = if self.active_tab < kept_count { TAB_PINNED_W } else { width };
                scroll = scroll.min(left).max(left + wide - strip.width());
            }
            scroll = scroll.clamp(0.0, (along(count as f32) - TAB_GAP - strip.width()).max(0.0));
            // The tab at the pointer, and how much wider it has to be to reach it
            let mut stretch = (usize::MAX, 0.0);
            if let Some(h) = hold {
                let at = h.at.min(count - 1);
                let (held_scroll, wider) = h.settle(strip.left() + along(at as f32) + width);
                stretch = (at, wider * hold_t);
                if h.active {
                    scroll = held_scroll;
                    material::reset_anim(&ctx, scroll_id.with("at"), scroll);
                }
            }
            ctx.data_mut(|d| d.insert_temp(scroll_id, (scroll, now)));
            let shift = material::animate_value(&ctx, scroll_id.with("at"), scroll, material::GLIDE);
            let left_edge = strip.left() - shift;

            let mut switch_to = None;
            let mut close = None;
            let mut menu_at = None;
            let mut drag_to: Option<(usize, usize)> = None;
            let top = row.center().y - TAB_HEIGHT / 2.0;
            let active = self.active_tab;
            let entering = self.tab_enter.take();
            // The tab being dragged is drawn last, over the others
            let order = (0..count).filter(|i| Some(*i) != dragged).chain(dragged);
            let mut last_right = strip.left();
            // Quiet neighbours get a thin line between them
            let mut quiet = vec![None; count];
            let full_clip = ui.clip_rect();
            ui.set_clip_rect(full_clip.intersect(strip.expand2(egui::vec2(1.0, 0.0))));
            for idx in order {
                let id = self.tabs[idx].id;
                let tab_id = ui.make_persistent_id(("tab", id));
                let grow_id = ui.make_persistent_id(("tab_grow", id));
                if entering == Some(id) {
                    material::reset_anim(&ctx, grow_id, 0.0);
                }
                if held.is_some() {
                    material::reset_anim(&ctx, grow_id, 1.0);
                    material::reset_anim(&ctx, grow_id.with("at"), idx as f32);
                }
                let grow = material::animate_value(&ctx, grow_id, 1.0, material::GLIDE).clamp(0.0, 1.0);
                let grab_id = tab_id.with("grab");
                let mut at = material::animate_value(&ctx, grow_id.with("at"), idx as f32, material::GLIDE);
                if Some(idx) == dragged && let (Some(p), Some(grab)) = (ctx.input(|i| i.pointer.latest_pos()), ctx.data(|d| d.get_temp::<f32>(grab_id))) {
                    // It goes with the pointer, and trades places once it is more than half way over a neighbour
                    let own = if idx < kept_count { 0..kept_count } else { kept_count..count };
                    at = place(p.x - grab - left_edge).clamp(own.start as f32, own.end as f32 - 1.0);
                    material::reset_anim(&ctx, grow_id.with("at"), at);
                    let over = at.round() as usize;
                    if over != idx {
                        drag_to = Some((idx, over));
                    }
                    ctx.set_cursor_icon(egui::CursorIcon::Grabbing);
                    ctx.request_repaint();
                }
                let pinned = idx < kept_count;
                let small = material::animate(&ctx, tab_id.with("pinned"), pinned);
                let rect = egui::Rect::from_min_size(egui::pos2(left_edge + along(at) + if idx > stretch.0 { stretch.1 } else { 0.0 }, top), egui::vec2(egui::lerp(width..=TAB_PINNED_W, small) * grow + if idx == stretch.0 { stretch.1 } else { 0.0 }, TAB_HEIGHT));
                last_right = last_right.max(rect.right());
                if !rect.intersects(strip) {
                    continue;
                }
                let (icon, title) = self.tab_label(idx);
                let tab_path = self.tabs[idx].saved.as_ref().map_or(&self.current_path, |s| &s.current_path).clone();
                let own_icon = self.places.iter().find(|p| p.path == tab_path).map(|p| p.icon).filter(|_| icon == icons::FOLDER);
                self.drop_zones.push(super::dnd::DropZone { rect: rect.intersect(strip), dest: tab_path });
                let mut resp = ui.interact(rect, tab_id, egui::Sense::click_and_drag());
                if pinned {
                    resp = resp.on_hover_text(&title);
                }
                if resp.drag_started() && let Some(press) = ctx.input(|i| i.pointer.press_origin()) {
                    ctx.data_mut(|d| d.insert_temp(grab_id, press.x - rect.left()));
                }
                let fx = material::fx(ui, tab_id, &resp, true, &material::FxSpec::ROW);
                let on = material::animate(&ctx, tab_id.with("on"), idx == active);
                let grown = material::animate_value(&ctx, tab_id.with("grow"), if idx == active { 1.0 } else { 0.7 }, material::GLIDE).min(1.0);
                if Some(idx) == dragged {
                    ui.painter().rect_filled(material::snap(ui.painter(), rect), glass::round(rect), theme.surface0.to_opaque());
                }
                let pill = egui::Rect::from_center_size(rect.center(), egui::vec2(rect.width() * grown, rect.height()));
                ui.painter().rect_filled(pill, glass::round(pill), glass::film_high(&theme).gamma_multiply(on));
                material::paint_fill(ui.painter(), rect, glass::round(rect), glass::film(&theme).gamma_multiply(fx.hover * (1.0 - on)), &fx);
                if on < 0.5 && fx.hover < 0.5 {
                    quiet[idx] = Some(rect);
                }

                let color = material::lerp_color(theme.subtext0, theme.text, fx.hover.max(on));
                let icon_color = material::lerp_color(color, theme.mauve, on);
                if pinned {
                    // Only its icon; plain folders would all look the same, so those add their first letter
                    let letter = title.chars().next().filter(|_| icon == icons::FOLDER && own_icon.is_none()).map(|c| c.to_uppercase().to_string());
                    let x = rect.center().x - if letter.is_some() { 7.0 } else { 0.0 };
                    material::paint_icon(ui.painter(), egui::pos2(x, rect.center().y), own_icon.unwrap_or(icon), material::ICON_SM, icon_color);
                    if let Some(letter) = letter {
                        material::paint_label(ui, x + 11.0, rect.center().y, &letter, material::FONT_BODY, color, 16.0);
                    }
                    if resp.clicked() {
                        switch_to = Some(idx);
                    } else if resp.secondary_clicked() && let Some(pos) = resp.interact_pointer_pos() {
                        menu_at = Some((pos, MenuTarget::Tab(id)));
                    }
                    continue;
                }
                material::paint_icon(ui.painter(), egui::pos2(rect.left() + 16.0, rect.center().y), own_icon.unwrap_or(icon), material::ICON_SM, icon_color);
                let close_rect = egui::Rect::from_center_size(egui::pos2(rect.right() - 17.0, rect.center().y), egui::vec2(22.0, 22.0));
                #[cfg(test)]
                ctx.data_mut(|d| d.insert_temp(egui::Id::unique(("tab_x", idx)), close_rect.center()));
                let close_resp = ui.interact(close_rect, tab_id.with("x"), egui::Sense::click());
                let close_t = material::animate_for(&ctx, tab_id.with("xs"), resp.hovered() || close_resp.hovered() || idx == active, material::ANIM_FAST);
                if close_t > 0.01 {
                    let cfx = material::fx(ui, tab_id.with("x"), &close_resp, true, &material::FxSpec::ICON);
                    let r = material::scaled(close_rect, cfx.scale);
                    material::paint_fill(ui.painter(), r, material::pill(r), material::row_layer(&theme, &cfx).gamma_multiply(close_t), &cfx);
                    material::paint_icon(ui.painter(), close_rect.center(), icons::CLOSE, material::ICON_XS, color.gamma_multiply(close_t));
                }
                let label_right = rect.right() - 8.0 - 22.0 * close_t.max(if idx == active { 1.0 } else { 0.0 }) - 4.0;
                let room = label_right - rect.left() - 32.0;
                // Not a lone "…"
                if room >= 22.0 {
                    material::paint_label(ui, rect.left() + 32.0, rect.center().y, &title, material::FONT_BODY, color, room);
                }

                if close_resp.clicked() || resp.middle_clicked() {
                    close = Some((idx, rect.right()));
                } else if resp.clicked() {
                    switch_to = Some(idx);
                } else if resp.secondary_clicked() && let Some(pos) = resp.interact_pointer_pos() {
                    menu_at = Some((pos, MenuTarget::Tab(id)));
                }
            }
            for pair in quiet.windows(2) {
                if let [Some(left), Some(_)] = pair {
                    let line = egui::Rect::from_center_size(egui::pos2(left.right() + TAB_GAP / 2.0, left.center().y), egui::vec2(1.0, 16.0));
                    ui.painter().rect_filled(material::snap(ui.painter(), line), 0, theme.with_alpha(theme.text, material::ALPHA_DIVIDER * 2));
                }
            }
            ui.set_clip_rect(full_clip);

            let mut tabs_end = last_right.min(strip.right());
            if let Some(h) = plus_hold {
                tabs_end = egui::lerp(tabs_end..=h.right.min(full_right), plus_t);
            }
            let plus = egui::Rect::from_center_size(egui::pos2(tabs_end + plus_w / 2.0, row.center().y), egui::vec2(TAB_HEIGHT, TAB_HEIGHT));
            #[cfg(test)]
            ctx.data_mut(|d| d.insert_temp(egui::Id::unique("tab_plus"), plus.center()));
            let plus_id = ui.make_persistent_id("tab_new");
            let resp = ui.interact(plus, plus_id, egui::Sense::click()).on_hover_text(tr("New tab"));
            let fx = material::fx(ui, plus_id, &resp, true, &material::FxSpec::ICON);
            let r = material::scaled(plus, fx.scale);
            material::paint_fill(ui.painter(), r, material::pill(r), material::row_layer(&theme, &fx), &fx);
            material::paint_icon(ui.painter(), plus.center(), icons::ADD, material::ICON_MD, material::lerp_color(theme.subtext1, theme.text, fx.hover));
            let new_tab = resp.clicked();

            if main {
                let spot = egui::Rect::from_center_size(egui::pos2(row.right() - material::CLOSE_BUTTON / 2.0, row.center().y), egui::Vec2::splat(material::CLOSE_BUTTON));
                let shut = ui
                    .scope_builder(egui::UiBuilder::new().max_rect(spot), |ui| material::filled_icon_button(ui, "btn_close_window", icons::CLOSE, &theme, material::CLOSE_BUTTON, tr("Close"), None))
                    .inner;
                if shut.clicked() {
                    ctx.send_viewport_cmd(egui::ViewportCommand::Close);
                }
            }

            if let Some((from, to)) = drag_to {
                self.move_tab(from, to);
            }
            if let Some((idx, right)) = close {
                self.close_tab(&ctx, idx);
                ctx.data_mut(|d| d.insert_temp(hold_id, Hold { right, at: idx, width, count: self.tabs.len(), active: true }));
                ctx.request_repaint();
            } else if let Some(idx) = switch_to {
                self.switch_tab(idx);
            }
            if let Some((pos, target)) = menu_at {
                self.open_menu(&ctx, pos, target);
            }
            if new_tab {
                self.new_home_tab();
                let min = match plus_hold.filter(|h| h.active) {
                    Some(h) => h.min,
                    // With the row full already they scroll, as they do anyway
                    None => if tabs_end < full_right - 1.0 { TAB_HELD_W } else { TAB_MIN_W },
                };
                ctx.data_mut(|d| d.insert_temp(plus_hold_id, PlusHold { right: tabs_end, min, count: self.tabs.len(), active: true }));
                ctx.request_repaint();
            }
        });
    }

    /// Run a search again after a tab was shown; its results are not kept while it is parked.
    pub(super) fn resume_search(&mut self, ctx: &egui::Context) {
        if std::mem::take(&mut self.restart_search) {
            self.on_query_changed(ctx);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_tab_menu_closes_the_tabs_beside_it() {
        let work = std::env::temp_dir().join(format!("eclipse_tab_menu_{}", std::process::id()));
        for name in ["a", "b", "c", "d"] {
            std::fs::create_dir_all(work.join(name)).unwrap();
        }
        let ctx = egui::Context::default();
        let mut app = EclipseApp::new(work.join("a"), ShellTheme::default(), Settings::default(), &ctx);
        for name in ["b", "c", "d"] {
            app.new_tab(work.join(name));
        }
        let folders = |app: &EclipseApp| app.session().0.iter().map(|p| p.file_name().unwrap().to_string_lossy().into_owned()).collect::<Vec<_>>();
        assert_eq!(folders(&app), ["a", "b", "c", "d"]);
        app.move_tab(3, 0);
        assert_eq!((folders(&app), app.active_tab), (["d", "a", "b", "c"].map(String::from).to_vec(), 0));
        let a = app.tabs[1].id;
        app.switch_tab(3);
        app.duplicate_tab(a);
        assert_eq!(folders(&app), ["d", "a", "a", "b", "c"]);
        // The tab on show is among those that go: the one clicked takes its place
        app.switch_tab(4);
        app.close_tabs_beside(&ctx, a, false);
        assert_eq!((folders(&app), app.active_tab), (["d", "a"].map(String::from).to_vec(), 1));
        assert_eq!(app.current_path, work.join("a").canonicalize().unwrap());
        app.reopen_tab();
        app.close_tabs_beside(&ctx, a, true);
        assert_eq!((folders(&app), app.tabs.len()), (vec!["a".to_string()], 1));
        let _ = std::fs::remove_dir_all(&work);
    }

    /// Clicking the + again and again opens a tab each time, without moving the pointer.
    #[test]
    fn the_new_tab_button_stays_under_the_pointer() {
        let work = std::env::temp_dir().join(format!("eclipse_tab_plus_{}", std::process::id()));
        std::fs::create_dir_all(&work).unwrap();
        // (tabs, pinned, frames between clicks)
        for (tabs, pinned, pause) in [(1usize, 0usize, 1usize), (1, 0, 40), (3, 1, 7), (5, 0, 40), (12, 0, 7), (24, 2, 40)] {
            let ctx = egui::Context::default();
            crate::ui::fonts::install(&ctx, None);
            let mut app = EclipseApp::new(work.clone(), ShellTheme::default(), Settings::default(), &ctx);
            for _ in 1..tabs {
                app.new_tab(work.clone());
            }
            for idx in 0..pinned {
                let id = app.tabs[idx].id;
                app.toggle_tab_pin(id);
            }
            let mut time = 0.0;
            let mut frame = |app: &mut EclipseApp, events: Vec<egui::Event>| {
                time += 1.0 / 60.0;
                let raw = egui::RawInput { screen_rect: Some(egui::Rect::from_min_size(egui::Pos2::ZERO, egui::vec2(1200.0, 700.0))), time: Some(time), events, ..Default::default() };
                ctx.run_ui(raw, |ui| app.render_tab_bar(ui)).textures_delta.clear();
            };
            let press = |pos, pressed| egui::Event::PointerButton { pos, button: egui::PointerButton::Primary, pressed, modifiers: egui::Modifiers::NONE };
            let plus = |ctx: &egui::Context| ctx.data(|d| d.get_temp::<egui::Pos2>(egui::Id::unique("tab_plus"))).unwrap();
            for _ in 0..120 {
                frame(&mut app, Vec::new());
            }
            let spot = plus(&ctx);
            frame(&mut app, vec![egui::Event::PointerMoved(spot)]);
            for click in 0..12 {
                let before = app.tabs.len();
                frame(&mut app, vec![press(spot, true)]);
                frame(&mut app, vec![press(spot, false)]);
                assert_eq!(app.tabs.len(), before + 1, "click {click} from {tabs} tabs, {pinned} pinned");
                for _ in 0..pause {
                    frame(&mut app, Vec::new());
                    assert!((plus(&ctx).x - spot.x).abs() < 0.6, "the + moved after click {click} from {tabs} tabs");
                }
            }
            // Away from the tabs they spread out again
            frame(&mut app, vec![egui::Event::PointerMoved(egui::pos2(600.0, 500.0))]);
            for _ in 0..120 {
                frame(&mut app, Vec::new());
            }
            assert!(plus(&ctx).x > 1100.0, "{} tabs should fill the row", app.tabs.len());
        }
        let _ = std::fs::remove_dir_all(&work);
    }

    /// Clicking where the first × was closes one tab after the other, without moving the pointer.
    #[test]
    fn the_next_close_button_comes_to_the_pointer() {
        let work = std::env::temp_dir().join(format!("eclipse_tab_hold_{}", std::process::id()));
        std::fs::create_dir_all(&work).unwrap();
        // (tabs, pinned, which one is clicked first, closed with that many clicks)
        for (tabs, pinned, first, clicks) in [(5usize, 0usize, 1usize, 4usize), (5, 0, 4, 4), (6, 2, 5, 4), (6, 2, 3, 4), (24, 0, 23, 20), (24, 0, 5, 20)] {
            let ctx = egui::Context::default();
            crate::ui::fonts::install(&ctx, None);
            let mut app = EclipseApp::new(work.clone(), ShellTheme::default(), Settings::default(), &ctx);
            for _ in 1..tabs {
                app.new_tab(work.clone());
            }
            for idx in 0..pinned {
                let id = app.tabs[idx].id;
                app.toggle_tab_pin(id);
            }
            app.switch_tab(first);
            let mut time = 0.0;
            let mut frame = |app: &mut EclipseApp, events: Vec<egui::Event>| {
                time += 1.0 / 60.0;
                let raw = egui::RawInput { screen_rect: Some(egui::Rect::from_min_size(egui::Pos2::ZERO, egui::vec2(1200.0, 700.0))), time: Some(time), events, ..Default::default() };
                ctx.run_ui(raw, |ui| app.render_tab_bar(ui)).textures_delta.clear();
            };
            let press = |pos, pressed| egui::Event::PointerButton { pos, button: egui::PointerButton::Primary, pressed, modifiers: egui::Modifiers::NONE };
            for _ in 0..120 {
                frame(&mut app, Vec::new());
            }
            let spot = ctx.data(|d| d.get_temp::<egui::Pos2>(egui::Id::unique(("tab_x", first)))).unwrap();
            frame(&mut app, vec![egui::Event::PointerMoved(spot)]);
            for click in 0..clicks {
                let before = app.tabs.len();
                frame(&mut app, vec![press(spot, true)]);
                frame(&mut app, vec![press(spot, false)]);
                assert_eq!(app.tabs.len(), before - 1, "click {click} of {tabs} tabs, {pinned} pinned, from {first}");
                assert_eq!(app.pinned_count(), pinned);
                frame(&mut app, Vec::new());
            }
            // Away from the tabs they go back to their usual width
            frame(&mut app, vec![egui::Event::PointerMoved(egui::pos2(600.0, 500.0))]);
            assert!(!ctx.data(|d| d.get_temp::<Hold>(egui::Id::unique("tab_hold"))).unwrap().active);
        }
        let _ = std::fs::remove_dir_all(&work);
    }

    #[test]
    fn pinned_tabs_stay_first_and_come_back() {
        let work = std::env::temp_dir().join(format!("eclipse_tab_pins_{}", std::process::id()));
        for name in ["a", "b", "c", "d"] {
            std::fs::create_dir_all(work.join(name)).unwrap();
        }
        let work = work.canonicalize().unwrap();
        let ctx = egui::Context::default();
        let open = |settings: Settings, name: &str| EclipseApp::new(work.join(name), ShellTheme::default(), settings, &ctx);
        let shown = |app: &EclipseApp| {
            let path = |i: usize| app.tabs[i].saved.as_ref().map_or(&app.current_path, |s| &s.current_path).file_name().unwrap().to_string_lossy().into_owned();
            (0..app.tabs.len()).map(|i| path(i) + if app.tabs[i].pinned.is_some() { "*" } else { "" }).collect::<Vec<_>>().join(" ")
        };
        let saved = |app: &EclipseApp| app.settings.pinned_tabs.iter().map(|p| p.file_name().unwrap().to_string_lossy().into_owned()).collect::<Vec<_>>().join(" ");
        let mut app = open(Settings::default(), "a");
        for name in ["b", "c", "d"] {
            app.new_tab(work.join(name));
        }
        let ids: Vec<u64> = app.tabs.iter().map(|t| t.id).collect();
        app.toggle_tab_pin(ids[2]);
        app.toggle_tab_pin(ids[1]);
        assert_eq!((shown(&app), saved(&app)), ("c* b* a d".into(), "c b".into()));
        assert_eq!(app.current_path, work.join("d"), "the tab on show stays");
        // Neither kind can be dragged among the other
        app.move_tab(0, 3);
        app.move_tab(3, 0);
        assert_eq!((shown(&app), saved(&app)), ("b* c* d a".into(), "b c".into()));
        // A new tab opened from a pinned one goes after all of them
        app.switch_tab(0);
        app.new_tab(work.join("a"));
        assert_eq!(shown(&app), "b* c* a d a");
        app.close_tabs_beside(&ctx, ids[3], true);
        assert_eq!(shown(&app), "b* c* d");

        // The next window: the folder it opens with is one of them, and one is gone for now
        std::fs::rename(work.join("c"), work.join("away")).unwrap();
        let mut again = open(app.settings.clone(), "b");
        again.restore_pinned();
        assert_eq!((shown(&again), saved(&again)), ("b*".into(), "b c".into()));
        std::fs::rename(work.join("away"), work.join("c")).unwrap();
        let mut again = open(app.settings.clone(), "a");
        again.restore_pinned();
        assert_eq!((shown(&again), again.active_tab), ("b* c* a".into(), 2));
        assert!(again.session().0 == [work.join("a")]);
        // Closing one lets go of it, reopening pins it again
        again.close_tab(&ctx, 0);
        assert_eq!((shown(&again), saved(&again)), ("c* a".into(), "c".into()));
        again.reopen_tab();
        assert_eq!((shown(&again), saved(&again)), ("b* c* a".into(), "b c".into()));
        let id = again.tabs[0].id;
        again.toggle_tab_pin(id);
        assert_eq!((shown(&again), saved(&again)), ("c* b a".into(), "c".into()));
        let _ = std::fs::remove_dir_all(&work);
    }
}
