//! What the terminal version knows and what each key does. Nothing here touches the terminal, so
//! the tests press keys and look at the files.
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use eframe::egui;
use ratatui::crossterm::event::{KeyCode, KeyEvent, KeyModifiers, MouseButton, MouseEvent, MouseEventKind};
use ratatui::layout::{Position, Rect};

use super::preview::Previews;
use crate::fs::engine::{self, ConflictRequest, Decision, Effect, Engine, Event, JobKind, JobState, Op, Outcome};
use crate::fs::file_item::FileItem;
use crate::fs::history::{self, Edit, History, UndoEntry};
use crate::fs::places::Place;
use crate::fs::scanner::{self, ListOptions, SortBy, SortOrder, TypeFilter};
use crate::fs::search::{Search, SearchOptions};
use crate::fs::watch::Watcher;
use crate::fs::{apps, drives, network, recent, safe, trash};
use crate::i18n::{tr, tr_dyn, trf, trn};
use crate::settings::Settings;

/// A folder that keeps changing is read again this often at most.
const SETTLE: Duration = Duration::from_millis(300);
const DOUBLE_CLICK: Duration = Duration::from_millis(400);
/// How long a message stays.
const MESSAGE: Duration = Duration::from_secs(6);

pub struct Tab {
    id: u64,
    pub path: PathBuf,
    items: Vec<FileItem>,
    /// The items the filter lets through, as indexes.
    shown: Vec<usize>,
    pub cursor: usize,
    /// The first row on screen; the view keeps the cursor in sight with it.
    pub top: usize,
    marked: HashSet<PathBuf>,
    /// Where a range began, while one is being picked.
    range: Option<usize>,
    pub filter: String,
    /// What was searched for, while the rows are results instead of the folder's own.
    pub query: Option<String>,
    pub error: Option<String>,
    /// The row last stood on in each folder.
    seen: HashMap<PathBuf, PathBuf>,
}

impl Tab {
    fn new(id: u64, path: PathBuf) -> Self {
        Self { id, path, items: Vec::new(), shown: Vec::new(), cursor: 0, top: 0, marked: HashSet::new(), range: None, filter: String::new(), query: None, error: None, seen: HashMap::new() }
    }

    pub fn len(&self) -> usize {
        self.shown.len()
    }

    pub fn row(&self, at: usize) -> Option<&FileItem> {
        self.shown.get(at).and_then(|&i| self.items.get(i))
    }

    pub fn here(&self) -> Option<&FileItem> {
        self.row(self.cursor)
    }

    pub fn is_marked(&self, at: usize) -> bool {
        let ranged = self.range.is_some_and(|from| (from.min(self.cursor)..=from.max(self.cursor)).contains(&at));
        ranged || self.row(at).is_some_and(|i| self.marked.contains(&i.path))
    }

    pub fn marks(&self) -> usize {
        (0..self.len()).filter(|&at| self.is_marked(at)).count()
    }

    /// What an action works on: the marked rows, or the one under the cursor. Never rows that a
    /// filter hides.
    fn picked(&self) -> Vec<PathBuf> {
        let marked: Vec<PathBuf> = (0..self.len()).filter(|&at| self.is_marked(at)).filter_map(|at| self.row(at)).map(|i| i.path.clone()).collect();
        if marked.is_empty() { self.here().map(|i| i.path.clone()).into_iter().collect() } else { marked }
    }

    fn unmark(&mut self) {
        self.marked.clear();
        self.range = None;
    }

    /// Turn the range being picked into marks.
    fn settle_range(&mut self) {
        if self.range.is_some() {
            let rows: Vec<PathBuf> = (0..self.len()).filter(|&at| self.is_marked(at)).filter_map(|at| self.row(at)).map(|i| i.path.clone()).collect();
            self.marked.extend(rows);
            self.range = None;
        }
    }

    fn apply_filter(&mut self) {
        let on = self.here().map(|i| i.path.clone());
        let words = self.filter.to_lowercase();
        self.shown = (0..self.items.len()).filter(|&i| words.is_empty() || self.items[i].name.to_lowercase().contains(&words)).collect();
        self.stand_on(on.as_deref());
    }

    /// Put the cursor on `path`, or leave it where it is when that is not listed.
    fn stand_on(&mut self, path: Option<&Path>) {
        if let Some(at) = path.and_then(|p| self.shown.iter().position(|&i| self.items[i].path == p)) {
            self.cursor = at;
        }
        self.cursor = self.cursor.min(self.len().saturating_sub(1));
    }
}

pub enum Line {
    New,
    Rename(PathBuf),
    Filter,
    Search,
}

pub enum Sure {
    Delete(Vec<PathBuf>),
    Run(PathBuf),
    Stop,
    Quit,
}

/// A question on screen; it gets every key until it is answered.
pub enum Ask {
    Line { kind: Line, text: String, at: usize, error: Option<String> },
    Sure { kind: Sure, question: String },
    Conflict(ConflictRequest),
    Sort,
    Places { list: Vec<(String, PathBuf, &'static str)>, at: usize },
    Keys { top: usize },
}

/// Something only the loop around the terminal can do.
pub enum Want {
    Shell(PathBuf),
    Edit(PathBuf),
}

/// Where things were last drawn, for the mouse.
#[derive(Default)]
pub struct Spots {
    pub parent: Rect,
    pub parent_top: usize,
    pub list: Rect,
    pub tabs: Vec<(Rect, usize)>,
}

pub struct App {
    pub ctx: egui::Context,
    pub settings: Settings,
    pub tabs: Vec<Tab>,
    pub active: usize,
    next_tab: u64,
    pub options: ListOptions,
    /// The folder above the open one, listed beside it.
    pub above: Vec<FileItem>,
    pub engine: Engine,
    history: History,
    history_job: Option<u64>,
    clipboard: Option<(Vec<PathBuf>, bool)>,
    pub ask: Option<Ask>,
    conflicts: std::collections::VecDeque<ConflictRequest>,
    message: Option<(String, Instant)>,
    pub previews: Previews,
    search: Search,
    search_tab: Option<u64>,
    watcher: Option<Watcher>,
    changed: Option<Instant>,
    pub free: Option<u64>,
    pub want: Option<Want>,
    pub done: bool,
    pub spots: Spots,
    click: Option<(usize, Instant)>,
    /// Off in the tests: the system clipboard and other programs are left alone.
    outside: bool,
}

fn count(paths: &[PathBuf]) -> String {
    match paths {
        [one] => format!("“{}”", name_of(one)),
        many => trn(many.len(), "{} item", "{} items"),
    }
}

fn name_of(path: &Path) -> String {
    path.file_name().unwrap_or(path.as_os_str()).to_string_lossy().into_owned()
}

impl App {
    pub fn new(path: PathBuf, settings: Settings, outside: bool) -> Self {
        let ctx = egui::Context::default();
        // Files on a server have no trash, so it has to be known which ones are
        let _ = network::list_mounts();
        let options = ListOptions { show_hidden: settings.show_hidden, sort_by: settings.sort_by, sort_order: settings.sort_order, folders_first: settings.folders_first, type_filter: TypeFilter::All };
        let mut app = Self {
            tabs: vec![Tab::new(0, path.clone())],
            active: 0,
            next_tab: 1,
            options,
            above: Vec::new(),
            engine: Engine::new(&ctx),
            history: History::default(),
            history_job: None,
            clipboard: None,
            ask: None,
            conflicts: Default::default(),
            message: None,
            previews: Previews::default(),
            search: Search::new(),
            search_tab: None,
            watcher: Watcher::new(&ctx),
            changed: None,
            free: None,
            want: None,
            done: false,
            spots: Spots::default(),
            click: None,
            outside,
            settings,
            ctx,
        };
        app.go(path);
        app
    }

    pub fn tab(&self) -> &Tab {
        &self.tabs[self.active]
    }

    pub fn tab_mut(&mut self) -> &mut Tab {
        &mut self.tabs[self.active]
    }

    pub fn say(&mut self, text: impl Into<String>) {
        self.message = Some((text.into(), Instant::now()));
    }

    pub fn message(&self) -> Option<&str> {
        self.message.as_ref().map(|(text, _)| text.as_str())
    }

    pub fn in_trash(&self) -> bool {
        trash::contains(&self.tab().path)
    }

    // Moving around

    fn go(&mut self, path: PathBuf) {
        let tab = &mut self.tabs[self.active];
        if self.search_tab == Some(tab.id) {
            self.search.cancel();
            self.search_tab = None;
        }
        if tab.query.is_none() && let Some(here) = tab.here().map(|i| i.path.clone()) {
            tab.seen.insert(tab.path.clone(), here);
        }
        // Going up lands on the folder just left
        let from = tab.path.ancestors().find(|p| p.parent() == Some(&path)).map(Path::to_path_buf);
        let on = from.or_else(|| tab.seen.get(&path).cloned());
        tab.path = path;
        tab.unmark();
        tab.filter.clear();
        tab.query = None;
        (tab.cursor, tab.top) = (0, 0);
        self.read();
        self.tab_mut().stand_on(on.as_deref());
    }

    /// List the open folder again. The cursor and the marks stay with their files.
    pub fn read(&mut self) {
        self.changed = None;
        let mut climbed = None;
        // Deleted or unplugged: the nearest folder that is still there
        while !self.tab().path.is_dir() && self.tab().path.symlink_metadata().is_err_and(|e| e.kind() == std::io::ErrorKind::NotFound) {
            let Some(up) = self.tab().path.parent().map(Path::to_path_buf) else { break };
            climbed.get_or_insert(name_of(&self.tab().path));
            let tab = self.tab_mut();
            (tab.path, tab.query) = (up, None);
        }
        if let Some(name) = climbed {
            self.say(trf("“{}” is no longer there", &[&name]));
        }
        let options = self.options.clone();
        let tab = &mut self.tabs[self.active];
        let on = tab.here().map(|i| i.path.clone());
        // Its numbers belong to the old list
        tab.shown.clear();
        if tab.query.is_some() {
            tab.items.retain(|i| i.path.symlink_metadata().is_ok());
            tab.error = None;
        } else {
            (tab.items, tab.error) = match scanner::read_folder(&tab.path, &options) {
                Ok(items) => (items, None),
                Err(err) => (Vec::new(), Some(if err.kind() == std::io::ErrorKind::PermissionDenied { tr("You don't have permission to open this folder").to_owned() } else { err.to_string() })),
            };
        }
        let there: HashSet<&PathBuf> = tab.items.iter().map(|i| &i.path).collect();
        tab.marked.retain(|p| there.contains(p));
        if tab.range.is_some_and(|r| r >= tab.items.len()) {
            tab.range = None;
        }
        tab.apply_filter();
        tab.stand_on(on.as_deref());
        let path = tab.path.clone();
        self.above = path.parent().and_then(|up| scanner::read_directory(up, &options).ok()).unwrap_or_default();
        self.free = drives::Space::of(&path).map(|s| s.free);
        if let Some(watcher) = &mut self.watcher {
            watcher.set(&[path]);
        }
    }

    fn open(&mut self) {
        let Some(item) = self.tab().here().cloned() else { return };
        if item.is_dir {
            self.go(item.path);
            return;
        }
        if self.in_trash() {
            self.say(tr("Restore it first to open it"));
            return;
        }
        if apps::program_kind(&item.path).is_some() {
            let question = trf("Run “{}”?", &[&item.name]);
            self.ask = Some(Ask::Sure { kind: Sure::Run(item.path), question });
            return;
        }
        if self.outside {
            recent::record(&item.path);
            if let Err(err) = open::that_detached(&item.path) {
                self.say(trf("Failed to open file: {}", &[&err]));
                return;
            }
        }
        self.say(trf("Opened {}", &[&count(&[item.path])]));
    }

    fn up(&mut self) {
        if self.tab().query.is_some() {
            let here = self.tab().path.clone();
            self.go(here);
        } else if let Some(up) = self.tab().path.parent().map(Path::to_path_buf) {
            self.go(up);
        }
    }

    fn step(&mut self, by: isize) {
        let tab = self.tab_mut();
        tab.cursor = tab.cursor.saturating_add_signed(by).min(tab.len().saturating_sub(1));
    }

    // Tabs

    fn new_tab(&mut self) {
        let path = self.tab().path.clone();
        self.active += 1;
        self.tabs.insert(self.active, Tab::new(self.next_tab, path.clone()));
        self.next_tab += 1;
        self.go(path);
    }

    fn switch(&mut self, to: usize) {
        if to < self.tabs.len() && to != self.active {
            self.active = to;
            self.read();
        }
    }

    fn close_tab(&mut self) {
        if self.tabs.len() == 1 {
            self.quit();
            return;
        }
        let gone = self.tabs.remove(self.active);
        if self.search_tab == Some(gone.id) {
            self.search.cancel();
            self.search_tab = None;
        }
        self.active = self.active.min(self.tabs.len() - 1);
        self.read();
    }

    // Files

    fn may_change(&mut self) -> bool {
        let ok = self.tab().query.is_none() && !self.in_trash();
        if !ok {
            self.say(tr("Open a regular folder first"));
        }
        ok
    }

    fn copy(&mut self, cut: bool) {
        let paths = self.tab().picked();
        if paths.is_empty() {
            return;
        }
        if cut && self.in_trash() {
            self.say(tr("Press r to restore files from the trash"));
            return;
        }
        if self.outside {
            crate::clipboard::set_files(&paths, cut);
        }
        self.say(if cut { trf("Cut {}. Press p where it should go", &[&count(&paths)]) } else { trf("Copied {}. Press p where it should go", &[&count(&paths)]) });
        self.clipboard = Some((paths, cut));
        self.tab_mut().unmark();
    }

    fn paste(&mut self) {
        // Files copied in another program count too
        let from_outside = if self.outside { crate::clipboard::get_files().filter(|(paths, _)| paths.iter().all(|p| p.symlink_metadata().is_ok())) } else { None };
        let Some((paths, cut)) = from_outside.or_else(|| self.clipboard.clone()) else {
            self.say(tr("Nothing to paste"));
            return;
        };
        if !self.may_change() {
            return;
        }
        let dest = self.tab().path.clone();
        let pairs: Vec<(PathBuf, PathBuf)> = paths.iter().filter_map(|p| p.file_name().map(|n| (p.clone(), dest.join(n)))).collect();
        if cut && pairs.iter().all(|(from, to)| from == to) {
            self.say(tr("They are already in this folder"));
            return;
        }
        let label = count(&paths);
        let (kind, op, title) = if cut { (JobKind::Move, Op::Move, trf("Moving {}", &[&label])) } else { (JobKind::Copy, Op::Copy, trf("Copying {}", &[&label])) };
        let key = if self.settings.queue_copies { engine::queue_key(op, &paths, &dest) } else { None };
        self.engine.spawn_queued(kind, title, String::new(), key, move |w| engine::transfer(w, op, pairs));
        if cut {
            self.clipboard = None;
        }
        self.message = None;
    }

    fn trash(&mut self) {
        if self.in_trash() {
            self.say(tr("Already in the trash. Press D to delete for good, r to restore"));
            return;
        }
        let paths = self.tab().picked();
        if paths.iter().any(|p| network::is_remote(p)) {
            self.say(tr("Files on a server have no trash. Press D to delete them for good"));
            return;
        }
        let (mut gone, mut kept, mut failed) = (Vec::new(), Vec::new(), Vec::new());
        for path in paths {
            match trash::trash(&path) {
                Ok(at) => {
                    kept.push(at);
                    gone.push(path);
                }
                Err(err) => failed.push(format!("{}: {err}", name_of(&path))),
            }
        }
        self.tab_mut().unmark();
        if !gone.is_empty() {
            let label = count(&gone);
            self.history.record(UndoEntry::new(trf("Move of {} to trash", &[&label]), kept.into_iter().map(Edit::Restore).collect()));
            self.say(trf("Moved {} to trash. Press u to undo", &[&label]));
        }
        if !failed.is_empty() {
            self.say(trf("Could not move to trash: {}", &[&failed.join(" · ")]));
        }
        self.read();
    }

    fn restore(&mut self) {
        let (mut back, mut failed) = (Vec::new(), Vec::new());
        for path in self.tab().picked() {
            if !trash::is_top_level(&path) {
                failed.push(trf("{}: only whole items can be restored", &[&name_of(&path)]));
                continue;
            }
            match trash::restore(&path) {
                Ok(at) => back.push(at),
                Err(err) => failed.push(format!("{}: {err}", name_of(&path))),
            }
        }
        self.tab_mut().unmark();
        if !back.is_empty() {
            let label = count(&back);
            self.history.record(UndoEntry::new(trf("Restoring of {}", &[&label]), back.into_iter().map(Edit::Trash).collect()));
            self.say(trf("Restored {}", &[&label]));
        }
        if !failed.is_empty() {
            self.say(failed.join(" · "));
        }
        self.read();
    }

    fn create(&mut self, text: &str) -> Result<(), String> {
        let text = text.trim();
        let (name, folder) = text.strip_suffix('/').map_or((text, false), |n| (n, true));
        let path = self.tab().path.join(valid(name)?);
        let made = if folder { std::fs::create_dir(&path) } else { std::fs::OpenOptions::new().write(true).create_new(true).open(&path).map(drop) };
        made.map_err(|err| taken(&err, name))?;
        self.history.record(UndoEntry::new(trf("Creation of {}", &[&name]), vec![Edit::Trash(path.clone())]));
        self.say(trf("Created {}", &[&name]));
        self.read();
        self.tab_mut().stand_on(Some(&path));
        Ok(())
    }

    fn rename(&mut self, path: &Path, text: &str) -> Result<(), String> {
        let name = valid(text.trim())?;
        // Also when its real name cannot be shown exactly: nothing was changed
        if name_of(path) == name {
            return Ok(());
        }
        let target = path.with_file_name(name);
        safe::rename_new(path, &target).map_err(|err| taken(&err, name))?;
        self.follow(&[(path.to_path_buf(), target.clone())]);
        self.history.record(UndoEntry::new(trf("Renaming of {}", &[&name_of(path)]), vec![Edit::Move { from: target.clone(), to: path.to_path_buf() }]));
        self.say(trf("Renamed to “{}”", &[&name]));
        if self.tab().query.is_some() && let Some(item) = FileItem::from_path(&target) {
            self.tab_mut().items.push(item);
        }
        self.read();
        self.tab_mut().stand_on(Some(&target));
        Ok(())
    }

    /// Favourites and pins go along with what was renamed or moved.
    fn follow(&self, pairs: &[(PathBuf, PathBuf)]) {
        let moved = |list: &mut Vec<PathBuf>| {
            let mut any = false;
            for path in list {
                if let Some((new, rest)) = pairs.iter().find_map(|(old, new)| Some((new, path.strip_prefix(old).ok()?.to_path_buf()))) {
                    *path = if rest.as_os_str().is_empty() { new.clone() } else { new.join(rest) };
                    any = true;
                }
            }
            any
        };
        Place::edit_bookmarks(moved);
        Place::edit_pins(moved);
    }

    fn favourite(&mut self) {
        let paths = self.tab().picked();
        if paths.is_empty() {
            return;
        }
        let mut removed = false;
        let saved = Place::edit_bookmarks(|all| {
            removed = paths.iter().all(|p| all.contains(p));
            if removed {
                all.retain(|p| !paths.contains(p));
            } else {
                let new: Vec<PathBuf> = paths.iter().filter(|p| !all.contains(p)).cloned().collect();
                all.extend(new);
            }
            true
        });
        self.say(match (saved, removed) {
            (false, _) => tr("The favourites could not be read"),
            (_, true) => tr("Removed from favourites"),
            _ => tr("Added to favourites"),
        });
        self.tab_mut().unmark();
    }

    fn run_history(&mut self, redo: bool) {
        if self.history_job.is_some() {
            return;
        }
        let entry = if redo { self.history.pop_redo() } else { self.history.pop_undo() };
        let Some(entry) = entry else {
            self.say(if redo { tr("Nothing to redo") } else { tr("Nothing to undo") });
            return;
        };
        let label = entry.label.clone();
        let title = if redo { trf("Redoing {}…", &[&label]) } else { trf("Undoing {}…", &[&label]) };
        self.history_job = Some(self.engine.spawn(JobKind::Other, title, String::new(), move |_| {
            let (inverse, error) = history::apply(entry);
            let effect = match inverse {
                Some(inverse) if redo => Effect::Redone(inverse),
                Some(inverse) => Effect::Undone(inverse),
                None => Effect::None,
            };
            match error {
                None => Outcome::done(if redo { trf("Redid: {}", &[&label]) } else { trf("Undid: {}", &[&label]) }).with(effect),
                Some(err) => Outcome::failed(err).with(effect),
            }
        }));
    }

    fn quit(&mut self) {
        if self.engine.running() {
            self.ask = Some(Ask::Sure { kind: Sure::Quit, question: tr("Files are still being worked on. Stop and quit?").to_owned() });
        } else {
            self.done = true;
        }
    }

    pub fn stop_jobs(&mut self) {
        for id in self.engine.jobs.iter().filter(|j| matches!(j.state, JobState::Running | JobState::Waiting)).map(|j| j.id).collect::<Vec<_>>() {
            self.engine.cancel(id);
        }
    }

    /// Everything that happens by itself. True when the screen has to be drawn again.
    pub fn tick(&mut self) -> bool {
        let mut fresh = self.engine.running();
        self.engine.sample();
        for event in self.engine.poll() {
            fresh = true;
            match event {
                Event::Conflict(request) => self.conflicts.push_back(request),
                // Archives are not opened here; dropping the question cancels the job
                Event::Password(_) => {}
                Event::Done { job, outcome } => self.finished(job, outcome),
            }
        }
        self.engine.prune(Duration::ZERO);
        if self.ask.is_none() && let Some(request) = self.conflicts.pop_front() && self.engine.jobs.iter().any(|j| j.id == request.job && j.state == JobState::Running) {
            self.ask = Some(Ask::Conflict(request));
        }
        if let Some(id) = self.search_tab {
            let found = self.search.poll();
            if let Some(tab) = self.tabs.iter_mut().find(|t| t.id == id) && !found.is_empty() {
                tab.items.extend(found);
                tab.apply_filter();
                fresh = true;
            }
            if !self.search.is_running() {
                self.search_tab = None;
                fresh = true;
            }
        }
        if let Some(watcher) = &self.watcher && watcher.events().count() > 0 {
            self.changed.get_or_insert_with(Instant::now);
        }
        if self.changed.is_some_and(|at| at.elapsed() >= SETTLE) {
            self.read();
            fresh = true;
        }
        if self.message.as_ref().is_some_and(|(_, at)| at.elapsed() >= MESSAGE) {
            self.message = None;
            fresh = true;
        }
        let here = self.tab().here().cloned();
        self.previews.want(here.as_ref()) || fresh
    }

    /// Something is going on that is worth looking at often.
    pub fn busy(&self) -> bool {
        self.engine.running() || self.search_tab.is_some() || self.previews.reading() || self.changed.is_some()
    }

    pub fn searching(&self) -> bool {
        self.search_tab == Some(self.tab().id)
    }

    fn finished(&mut self, job: u64, outcome: Outcome) {
        if self.history_job == Some(job) {
            self.history_job = None;
        }
        let entry = match outcome.effect {
            Effect::Record(entry) => {
                self.history.record(entry.clone());
                Some(entry)
            }
            Effect::Undone(entry) => {
                self.history.push_redo(entry.clone());
                Some(entry)
            }
            Effect::Redone(entry) => {
                self.history.push_undo(entry.clone());
                Some(entry)
            }
            Effect::None => None,
        };
        let mut pairs = Vec::new();
        for edit in entry.iter().flat_map(|e| &e.edits) {
            match edit {
                Edit::Move { from, to } => pairs.push((to.clone(), from.clone())),
                Edit::Renames(back) => pairs.extend(back.iter().map(|(new, old)| (old.clone(), new.clone()))),
                _ => {}
            }
        }
        if !pairs.is_empty() {
            self.follow(&pairs);
        }
        self.say(outcome.message);
        self.read();
    }

    // Keys

    pub fn key(&mut self, key: KeyEvent) {
        if let Some(ask) = self.ask.take() {
            self.answer(ask, key);
            return;
        }
        let ctrl = key.modifiers.contains(KeyModifiers::CONTROL);
        if key.modifiers.intersects(KeyModifiers::ALT | KeyModifiers::SUPER) {
            return;
        }
        let page = isize::from(self.spots.list.height as i16).max(2) - 1;
        match (key.code, ctrl) {
            (KeyCode::Char('c' | 'q'), true) | (KeyCode::Char('q'), false) => self.quit(),
            (KeyCode::Char('w'), true) => self.close_tab(),
            (KeyCode::Char('a'), true) => {
                let tab = self.tab_mut();
                tab.range = None;
                tab.marked = (0..tab.len()).filter_map(|at| tab.row(at)).map(|i| i.path.clone()).collect();
            }
            (KeyCode::Char('r'), true) => self.run_history(true),
            (KeyCode::Char('d'), true) => self.step(page / 2),
            (KeyCode::Char('u'), true) => self.step(-page / 2),
            (_, true) => {}
            (KeyCode::Down | KeyCode::Char('j'), _) => self.step(1),
            (KeyCode::Up | KeyCode::Char('k'), _) => self.step(-1),
            (KeyCode::PageDown, _) => self.step(page),
            (KeyCode::PageUp, _) => self.step(-page),
            (KeyCode::Home | KeyCode::Char('g'), _) => self.tab_mut().cursor = 0,
            (KeyCode::End | KeyCode::Char('G'), _) => self.step(isize::MAX),
            (KeyCode::Right | KeyCode::Char('l') | KeyCode::Enter, _) => self.open(),
            (KeyCode::Left | KeyCode::Char('h') | KeyCode::Backspace, _) => self.up(),
            (KeyCode::Char('~'), _) => {
                if let Some(home) = crate::home::home_dir() {
                    self.go(home);
                }
            }
            (KeyCode::Char(' '), _) => {
                let tab = self.tab_mut();
                tab.settle_range();
                if let Some(path) = tab.here().map(|i| i.path.clone()) && !tab.marked.remove(&path) {
                    tab.marked.insert(path);
                }
                self.step(1);
            }
            (KeyCode::Char('v'), _) => {
                let tab = self.tab_mut();
                if tab.range.is_some() { tab.settle_range() } else if tab.len() > 0 { tab.range = Some(tab.cursor) }
            }
            (KeyCode::Char('y'), _) => self.copy(false),
            (KeyCode::Char('x'), _) => self.copy(true),
            (KeyCode::Char('p'), _) => self.paste(),
            (KeyCode::Char('d') | KeyCode::Delete, _) if !key.modifiers.contains(KeyModifiers::SHIFT) => self.trash(),
            (KeyCode::Char('D') | KeyCode::Delete, _) => {
                let paths = self.tab().picked();
                if !paths.is_empty() {
                    let question = trf("Delete {} for good? This can't be undone.", &[&count(&paths)]);
                    self.ask = Some(Ask::Sure { kind: Sure::Delete(paths), question });
                }
            }
            (KeyCode::Char('a'), _) => {
                if self.may_change() {
                    self.line(Line::New, String::new());
                }
            }
            (KeyCode::Char('r') | KeyCode::F(2), _) => {
                if self.in_trash() {
                    self.restore();
                } else if self.tab().marks() > 1 {
                    self.say(tr("Pick one file to rename"));
                } else if let Some(path) = self.tab().picked().pop() {
                    self.line(Line::Rename(path.clone()), name_of(&path));
                }
            }
            (KeyCode::Char('u'), _) => self.run_history(false),
            (KeyCode::Char('/'), _) => {
                let text = self.tab().filter.clone();
                self.line(Line::Filter, text);
            }
            (KeyCode::Char('s'), _) => self.line(Line::Search, String::new()),
            (KeyCode::Char('f'), _) => self.favourite(),
            (KeyCode::Char('b'), _) => self.show_places(),
            (KeyCode::Char('.'), _) => {
                self.options.show_hidden = !self.options.show_hidden;
                self.say(if self.options.show_hidden { tr("Showing hidden files") } else { tr("Hiding hidden files") });
                self.read();
            }
            (KeyCode::Char(','), _) => self.ask = Some(Ask::Sort),
            (KeyCode::Char('t'), _) => self.new_tab(),
            (KeyCode::Tab, _) => self.switch((self.active + 1) % self.tabs.len()),
            (KeyCode::BackTab, _) => self.switch((self.active + self.tabs.len() - 1) % self.tabs.len()),
            (KeyCode::Char(n @ '1'..='9'), _) => self.switch(n as usize - '1' as usize),
            (KeyCode::Char('!'), _) => self.want = Some(Want::Shell(self.tab().path.clone())),
            (KeyCode::Char('e'), _) => {
                if let Some(item) = self.tab().here().filter(|i| !i.is_dir) {
                    self.want = Some(Want::Edit(item.path.clone()));
                }
            }
            (KeyCode::Char('?') | KeyCode::F(1), _) => self.ask = Some(Ask::Keys { top: 0 }),
            (KeyCode::Esc, _) => self.escape(),
            _ => {}
        }
    }

    /// Esc takes back one thing at a time.
    fn escape(&mut self) {
        let tab = self.tab_mut();
        if tab.range.is_some() || !tab.marked.is_empty() {
            tab.unmark();
        } else if !tab.filter.is_empty() {
            tab.filter.clear();
            tab.apply_filter();
        } else if tab.query.is_some() {
            self.up();
        } else if self.engine.running() {
            self.ask = Some(Ask::Sure { kind: Sure::Stop, question: tr("Stop what is running?").to_owned() });
        }
        self.message = None;
    }

    fn line(&mut self, kind: Line, text: String) {
        // Renaming starts before the extension
        let at = match kind {
            Line::Rename(_) => text.rfind('.').filter(|&i| i > 0).map_or(text.chars().count(), |i| text[..i].chars().count()),
            _ => text.chars().count(),
        };
        self.ask = Some(Ask::Line { kind, text, at, error: None });
    }

    fn show_places(&mut self) {
        use crate::ui::icons;
        let mut list: Vec<(String, PathBuf, &'static str)> = Place::default_places().into_iter().filter(|p| !crate::fs::places::is_virtual(&p.path)).map(|p| (tr_dyn(&p.name), p.path, p.icon)).collect();
        if self.outside {
            list.extend(drives::list(false).into_iter().filter(|p| p.drive.as_ref().is_none_or(|d| d.mounted)).map(|p| (p.name, p.path, p.icon)));
        }
        list.extend(Place::load_pins().into_iter().filter(|p| p.is_dir()).map(|p| (name_of(&p), p, icons::PIN)));
        list.extend(Place::load_bookmarks().into_iter().filter(|p| p.symlink_metadata().is_ok()).map(|p| (name_of(&p), p, icons::HEART)));
        let at = list.iter().position(|(_, p, _)| *p == self.tab().path).unwrap_or(0);
        self.ask = Some(Ask::Places { list, at });
    }

    fn jump(&mut self, path: PathBuf) {
        if path.is_dir() {
            self.go(path);
        } else if let Some(up) = path.parent() {
            self.go(up.to_path_buf());
            self.tab_mut().stand_on(Some(&path));
        }
    }

    fn answer(&mut self, ask: Ask, key: KeyEvent) {
        let ctrl = key.modifiers.contains(KeyModifiers::CONTROL);
        let leave = key.code == KeyCode::Esc || ctrl && key.code == KeyCode::Char('c');
        match ask {
            Ask::Line { kind, text, at, .. } => self.edit_line(kind, text, at, key, leave),
            Ask::Sure { kind, question } => match key.code {
                KeyCode::Char('y' | 'Y') if !ctrl => self.sure(kind),
                KeyCode::Char('n' | 'N' | 'q') | KeyCode::Esc | KeyCode::Enter => {}
                _ if leave => {}
                // Any other key could be a slip
                _ => self.ask = Some(Ask::Sure { kind, question }),
            },
            Ask::Conflict(request) => {
                let choice = match key.code {
                    _ if leave => Some((Decision::Cancel, false)),
                    KeyCode::Char(c) if !ctrl => match c.to_ascii_lowercase() {
                        'r' => Some(Decision::Replace),
                        'k' => Some(Decision::KeepBoth),
                        's' => Some(Decision::Skip),
                        'm' if request.can_merge() => Some(Decision::Merge),
                        _ => None,
                    }
                    .map(|d| (d, c.is_ascii_uppercase())),
                    _ => None,
                };
                match choice {
                    Some((decision, all)) => request.answer(decision, all),
                    None => self.ask = Some(Ask::Conflict(request)),
                }
            }
            Ask::Sort => {
                let by = match key.code {
                    KeyCode::Char('n') => Some(SortBy::Name),
                    KeyCode::Char('s') => Some(SortBy::Size),
                    KeyCode::Char('m') => Some(SortBy::Modified),
                    KeyCode::Char('t') => Some(SortBy::Type),
                    _ => None,
                };
                if let Some(by) = by {
                    self.options.sort_by = by;
                } else if key.code == KeyCode::Char('r') {
                    self.options.sort_order = if self.options.sort_order == SortOrder::Ascending { SortOrder::Descending } else { SortOrder::Ascending };
                } else {
                    return;
                }
                self.read();
            }
            Ask::Places { list, mut at } => {
                match key.code {
                    KeyCode::Down | KeyCode::Char('j') => at = (at + 1).min(list.len().saturating_sub(1)),
                    KeyCode::Up | KeyCode::Char('k') => at = at.saturating_sub(1),
                    KeyCode::Home | KeyCode::Char('g') => at = 0,
                    KeyCode::End | KeyCode::Char('G') => at = list.len().saturating_sub(1),
                    KeyCode::Enter | KeyCode::Right | KeyCode::Char('l') => {
                        if let Some((_, path, _)) = list.into_iter().nth(at) {
                            self.jump(path);
                        }
                        return;
                    }
                    KeyCode::Esc | KeyCode::Char('q' | 'b' | 'h') | KeyCode::Left => return,
                    _ if leave => return,
                    _ => {}
                }
                self.ask = Some(Ask::Places { list, at });
            }
            Ask::Keys { top } => match key.code {
                KeyCode::Down | KeyCode::Char('j') => self.ask = Some(Ask::Keys { top: top + 1 }),
                KeyCode::Up | KeyCode::Char('k') => self.ask = Some(Ask::Keys { top: top.saturating_sub(1) }),
                _ => {}
            },
        }
    }

    fn sure(&mut self, kind: Sure) {
        match kind {
            Sure::Delete(paths) => {
                let title = trf("Deleting {}", &[&count(&paths)]);
                self.tab_mut().unmark();
                self.engine.spawn(JobKind::Delete, title, String::new(), move |w| engine::delete_forever(w, paths));
            }
            Sure::Run(path) => {
                if self.outside && let Err(err) = apps::run_program(&path) {
                    self.say(trf("Failed to open file: {}", &[&err]));
                }
            }
            Sure::Stop => self.stop_jobs(),
            Sure::Quit => {
                self.stop_jobs();
                self.done = true;
            }
        }
    }

    fn edit_line(&mut self, kind: Line, mut text: String, mut at: usize, key: KeyEvent, leave: bool) {
        let filter = matches!(kind, Line::Filter);
        if leave {
            if filter {
                self.tab_mut().filter.clear();
                self.tab_mut().apply_filter();
            }
            return;
        }
        let byte = |text: &str, at: usize| text.char_indices().nth(at).map_or(text.len(), |(i, _)| i);
        let len = text.chars().count();
        match key.code {
            KeyCode::Enter => {
                let error = match &kind {
                    Line::New => self.create(&text).err(),
                    Line::Rename(path) => self.rename(&path.clone(), &text).err(),
                    Line::Filter => None,
                    Line::Search => {
                        self.start_search(text.trim());
                        None
                    }
                };
                if error.is_some() {
                    self.ask = Some(Ask::Line { kind, text, at, error });
                }
                return;
            }
            KeyCode::Char('u') if key.modifiers.contains(KeyModifiers::CONTROL) => {
                text.drain(..byte(&text, at));
                at = 0;
            }
            KeyCode::Char(c) if !key.modifiers.intersects(KeyModifiers::CONTROL | KeyModifiers::ALT) => {
                text.insert(byte(&text, at), c);
                at += 1;
            }
            KeyCode::Backspace if at > 0 => {
                at -= 1;
                text.remove(byte(&text, at));
            }
            KeyCode::Delete if at < len => {
                text.remove(byte(&text, at));
            }
            KeyCode::Left => at = at.saturating_sub(1),
            KeyCode::Right => at = (at + 1).min(len),
            KeyCode::Home => at = 0,
            KeyCode::End => at = len,
            _ => {}
        }
        if filter {
            self.tab_mut().filter.clone_from(&text);
            self.tab_mut().apply_filter();
        }
        self.ask = Some(Ask::Line { kind, text, at, error: None });
    }

    /// Pasted text goes into the line being typed, and is never taken as keys.
    pub fn pasted(&mut self, text: &str) {
        if matches!(self.ask, Some(Ask::Line { .. })) {
            for c in text.lines().next().unwrap_or_default().chars().filter(|c| !c.is_control()) {
                self.key(KeyEvent::new(KeyCode::Char(c), KeyModifiers::NONE));
            }
        }
    }

    fn start_search(&mut self, query: &str) {
        if query.is_empty() {
            return;
        }
        let root = self.tab().path.clone();
        self.search.start(&self.ctx, root, query.to_owned(), self.options.show_hidden, TypeFilter::All, SearchOptions::default());
        let tab = self.tab_mut();
        tab.unmark();
        tab.filter.clear();
        tab.items.clear();
        tab.shown.clear();
        (tab.cursor, tab.top, tab.error) = (0, 0, None);
        tab.query = Some(query.to_owned());
        self.search_tab = Some(self.tab().id);
    }

    pub fn mouse(&mut self, event: MouseEvent) {
        if self.ask.is_some() {
            return;
        }
        let at = Position::new(event.column, event.row);
        let row = |area: Rect, top: usize| area.contains(at).then(|| usize::from(at.y - area.y) + top);
        match event.kind {
            MouseEventKind::ScrollDown => self.step(3),
            MouseEventKind::ScrollUp => self.step(-3),
            MouseEventKind::Down(MouseButton::Left) => {
                if let Some(&(_, tab)) = self.spots.tabs.iter().find(|(area, _)| area.contains(at)) {
                    self.switch(tab);
                } else if let Some(row) = row(self.spots.list, self.tab().top).filter(|r| *r < self.tab().len()) {
                    self.tab_mut().cursor = row;
                    let again = self.click.take().is_some_and(|(before, when)| before == row && when.elapsed() < DOUBLE_CLICK);
                    if again { self.open() } else { self.click = Some((row, Instant::now())) }
                } else if let Some(path) = row(self.spots.parent, self.spots.parent_top).and_then(|r| self.above.get(r)).map(|i| i.path.clone()) {
                    self.jump(path);
                }
            }
            _ => {}
        }
    }
}

fn valid(name: &str) -> Result<&str, String> {
    if name.is_empty() || name == "." || name == ".." || name.contains(['/', '\0']) { Err(tr("Enter a valid name").to_owned()) } else { Ok(name) }
}

fn taken(err: &std::io::Error, name: &str) -> String {
    if err.kind() == std::io::ErrorKind::AlreadyExists { trf("“{}” already exists", &[&name]) } else { err.to_string() }
}
