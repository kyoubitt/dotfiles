//! The command bar: one field that finds an action, a place, an open tab or a settings page by
//! name. Actions come from the list of shortcuts and run through the same code as their keys, so
//! nothing here can behave differently from pressing them.
use super::*;
use crate::keymap::Action;

const WIDTH: f32 = 600.0;
const ROW: f32 = 40.0;
const ROWS_SHOWN: f32 = 9.0;
const RECENT_SHOWN: usize = 40;

/// What picking an entry does.
#[derive(Clone, PartialEq, Debug)]
enum Go {
    Run(Action),
    Path(PathBuf),
    Tab(u64),
    Settings(usize),
}

#[derive(Clone)]
struct Entry {
    icon: &'static str,
    label: String,
    /// What kind of thing it is, or the folder it is in.
    detail: String,
    hint: Option<String>,
    go: Go,
}

#[derive(Default)]
pub(super) struct CommandBar {
    pub(super) open: bool,
    query: String,
    entries: Vec<Entry>,
    selected: usize,
    /// The action picked, which the next look at the keyboard takes for a key press.
    pub(super) picked: Option<Action>,
    focus: bool,
}

/// How well `entry` answers what was typed: every word has to be there, and one at the start of the
/// name, or of a word in it, counts for more. Lower is better.
fn rank(entry: &Entry, words: &[String]) -> Option<usize> {
    let (label, detail) = (entry.label.to_lowercase(), entry.detail.to_lowercase());
    words.iter().enumerate().try_fold(0, |sum, (i, word)| {
        let place = if label.starts_with(word.as_str()) && i == 0 {
            0
        } else if label.split(|c: char| !c.is_alphanumeric()).any(|part| part.starts_with(word.as_str())) {
            1
        } else if label.contains(word.as_str()) {
            2
        } else if detail.contains(word.as_str()) {
            4
        } else {
            return None;
        };
        Some(sum + place)
    })
}

fn found(entries: &[Entry], query: &str) -> Vec<usize> {
    let words: Vec<String> = query.to_lowercase().split_whitespace().map(str::to_owned).collect();
    let mut hits: Vec<(usize, usize)> = entries.iter().enumerate().filter_map(|(i, e)| Some((rank(e, &words)?, i))).collect();
    hits.sort();
    hits.into_iter().map(|(_, i)| i).collect()
}

fn icon(action: Action) -> &'static str {
    use Action as A;
    match action {
        A::Open => icons::OPEN,
        A::ParentFolder => icons::ARROW_UP,
        A::Back => icons::CHEVRON_LEFT,
        A::Forward => icons::CHEVRON_RIGHT,
        A::Filter => icons::SEARCH,
        A::EditPath | A::Rename => icons::RENAME,
        A::ToggleHidden => icons::VISIBILITY,
        A::ZoomIn | A::ZoomOut => icons::RESIZE,
        A::ListView => icons::VIEW_LIST,
        A::GridView => icons::GRID_VIEW,
        A::CompactView => icons::VIEW_COMPACT,
        A::PinFolder => icons::PIN,
        A::Favourite => icons::HEART,
        A::Properties | A::InfoPanel => icons::INFO,
        A::Copy | A::CopyPath => icons::COPY,
        A::Cut => icons::CUT,
        A::Paste => icons::PASTE,
        A::SelectAll => icons::SELECT_ALL,
        A::InvertSelection => icons::SELECT_INVERSE,
        A::SelectPattern => icons::SELECT_PATTERN,
        A::SelectNone => icons::SELECT_OFF,
        A::Refresh => icons::REFRESH,
        A::NewFolder => icons::FOLDER_PLUS,
        A::NewFile => icons::FILE_PLUS,
        A::NewWindow => icons::NEW_WINDOW,
        A::Settings => icons::COG,
        A::ShowShortcuts => icons::KEYBOARD,
        A::Trash => icons::TRASH,
        A::DeleteForever => icons::DELETE_FOREVER,
        A::GoHome => icons::HOME,
        A::Quit | A::CloseTab => icons::CLOSE,
        A::NewTab => icons::NEW_TAB,
        A::NextTab | A::PrevTab => icons::TAB,
        A::ReopenTab | A::Undo => icons::UNDO,
        A::Redo => icons::REDO,
        A::Duplicate => icons::DUPLICATE,
        A::MakeLink => icons::LINK,
        A::Terminal | A::OpenTerminal | A::TerminalVersion => icons::TERMINAL,
        A::ShowJobs => icons::SYNC,
        A::QuickLook => icons::VISIBILITY,
        A::AssignTags => icons::TAG,
        A::ConnectToServer => icons::LAN_CONNECT,
        A::SplitView | A::SwitchSide => icons::SPLIT_VIEW,
        A::CopyAcross => icons::FOLDER_COPY,
        A::MoveAcross => icons::FOLDER_MOVE,
        A::FolderTree => icons::FOLDER_TREE,
        A::MoveDown | A::MoveUp | A::First | A::Last | A::ContextMenu | A::CommandBar => icons::MORE,
    }
}

impl EclipseApp {
    /// Whether `action` has something to do right now; the bar leaves the others out.
    fn has_use(&self, action: Action) -> bool {
        use Action as A;
        let picked = !self.selection.is_empty();
        let trash = self.in_trash();
        let folder = !trash && !is_virtual(&self.current_path);
        match action {
            A::MoveDown | A::MoveUp | A::First | A::Last | A::ContextMenu | A::CommandBar => false,
            A::Back => !self.back_history.is_empty(),
            A::Forward => !self.forward_history.is_empty(),
            A::ParentFolder => self.current_path.parent().is_some() || self.in_recent(),
            A::Open | A::CopyPath | A::DeleteForever | A::SelectNone => picked,
            A::Rename | A::Trash | A::Copy | A::Cut | A::Duplicate | A::MakeLink => picked && !trash,
            A::Favourite | A::PinFolder => !trash && (picked || folder),
            A::NewFile | A::NewFolder | A::OpenTerminal | A::TerminalVersion => folder,
            A::Paste => folder && self.clipboard.is_some(),
            A::CopyAcross | A::MoveAcross => picked && self.is_split(),
            A::SwitchSide => self.is_split(),
            A::QuickLook => picked && self.plugins.is_enabled("quick_look"),
            A::AssignTags => picked && self.plugins.is_enabled("tags"),
            A::Undo => self.history.undo_label().is_some(),
            A::Redo => self.history.redo_label().is_some(),
            A::ShowJobs => !self.engine.jobs.is_empty(),
            A::ReopenTab => !self.closed_tabs.is_empty(),
            A::NextTab | A::PrevTab => self.tabs.len() > 1,
            _ => true,
        }
    }

    fn command_entries(&self) -> Vec<Entry> {
        let mut entries: Vec<Entry> = Action::ALL
            .into_iter()
            .filter(|a| self.has_use(*a))
            .map(|a| Entry { icon: icon(a), label: a.label().to_owned(), detail: String::new(), hint: crate::keymap::hint(&self.settings.keybinds, a, self.settings.vim_keys), go: Go::Run(a) })
            .collect();
        let mut add = |icon, label: String, detail: String, go| entries.push(Entry { icon, label, detail, hint: None, go });
        for (idx, tab) in self.tabs.iter().enumerate().filter(|(idx, _)| *idx != self.active_tab) {
            let (icon, label) = self.tab_label(idx);
            add(icon, label, tr("Tab").to_owned(), Go::Tab(tab.id));
        }
        for place in self.places.iter().filter(|p| !p.path.as_os_str().is_empty()) {
            add(place.icon, tr_dyn(&place.name).to_string(), tr("Sidebar").to_owned(), Go::Path(place.path.clone()));
        }
        let name = |path: &Path| path.file_name().map_or_else(|| Self::path_text(path), |n| n.to_string_lossy().into_owned());
        let mut seen: Vec<PathBuf> = self.places.iter().map(|p| p.path.clone()).collect();
        let pins = self.pins.iter().map(|p| (p, icons::PIN));
        let favourites = self.bookmarks.iter().map(|p| (p, icons::HEART));
        for (path, icon) in pins.chain(favourites) {
            if !seen.contains(path) {
                add(icon, name(path), path.parent().map(Self::path_text).unwrap_or_default(), Go::Path(path.clone()));
                seen.push(path.clone());
            }
        }
        for path in recent::load().into_iter().filter(|p| !seen.contains(p) && p.is_dir()).take(RECENT_SHOWN) {
            add(icons::RECENT, name(&path), path.parent().map(Self::path_text).unwrap_or_default(), Go::Path(path.clone()));
        }
        for (idx, icon, label) in crate::settings_ui::categories() {
            add(icon, label.to_owned(), tr("Settings").to_owned(), Go::Settings(idx));
        }
        entries
    }

    pub(super) fn open_command_bar(&mut self) {
        self.jobs_popover = false;
        self.command_bar = CommandBar { open: true, focus: true, entries: self.command_entries(), ..Default::default() };
    }

    fn run_command(&mut self, ctx: &egui::Context, go: Go) {
        self.command_bar.open = false;
        // The keyboard goes back to the files, where the action's own key would have been pressed
        if let Some(id) = ctx.memory(|m| m.focused()) {
            ctx.memory_mut(|m| m.surrender_focus(id));
        }
        match go {
            Go::Run(action) => {
                self.command_bar.picked = Some(action);
                ctx.request_repaint();
            }
            Go::Tab(id) => {
                if let Some(idx) = self.tab_index(id) {
                    self.switch_tab(idx);
                }
            }
            Go::Settings(page) => self.open_settings_at(page),
            Go::Path(path) if is_virtual(&path) || path.is_dir() => self.navigate_to(path),
            Go::Path(path) => match FileItem::from_path(&path) {
                Some(item) => self.open_item(item),
                None => self.set_toast(trf("{} is no longer there", &[&Self::path_text(&path)])),
            },
        }
    }

    pub(super) fn render_command_bar(&mut self, ctx: &egui::Context) {
        let open = self.command_bar.open;
        let t = material::animate(ctx, egui::Id::unique("command_bar_anim"), open);
        if t <= 0.0 {
            return;
        }
        let theme = self.theme;
        let screen = ctx.content_rect();
        let width = WIDTH.min(screen.width() - 32.0);
        let mut go = None;
        let mut step = 0;
        if open {
            ctx.input_mut(|i| {
                step = i.count_and_consume_key(egui::Modifiers::NONE, egui::Key::ArrowDown) as isize - i.count_and_consume_key(egui::Modifiers::NONE, egui::Key::ArrowUp) as isize;
            });
        }
        let enter = open && ctx.input_mut(|i| i.consume_key(egui::Modifiers::NONE, egui::Key::Enter));
        let bar = &mut self.command_bar;
        let area = egui::Area::new(egui::Id::unique("command_bar"))
            .order(egui::Order::Foreground)
            .pivot(egui::Align2::CENTER_TOP)
            .fixed_pos(egui::pos2(screen.center().x, screen.top() + (screen.height() * 0.12).clamp(48.0, 130.0)))
            .interactable(open)
            .show(ctx, |ui| {
                ui.set_opacity(t);
                egui::Frame::new().fill(theme.mantle).corner_radius(material::radius_window()).shadow(ctx.global_style().visuals.window_shadow).inner_margin(8).show(ui, |ui| {
                    ui.set_width(width - 16.0);
                    ui.spacing_mut().item_spacing.y = 0.0;
                    let (field, _) = ui.allocate_exact_size(egui::vec2(ui.available_width(), 44.0), egui::Sense::hover());
                    ui.painter().rect_filled(field, glass::round(field), glass::film(&theme));
                    material::paint_icon(ui.painter(), egui::pos2(field.left() + 22.0, field.center().y), icons::SEARCH, material::ICON_MD, theme.subtext0);
                    let text = field.with_min_x(field.left() + 44.0).shrink2(egui::vec2(8.0, 6.0));
                    let edit = egui::TextEdit::singleline(&mut bar.query)
                        .id(egui::Id::unique("command_bar_field"))
                        .frame(egui::Frame::NONE)
                        .align(egui::Align2::LEFT_CENTER)
                        .font(egui::FontId::proportional(material::FONT_SUBTITLE))
                        .hint_text(tr("Type an action, a folder or a setting"));
                    let resp = ui.put(text, edit);
                    if std::mem::take(&mut bar.focus) {
                        resp.request_focus();
                    }
                    if resp.changed() {
                        bar.selected = 0;
                    }
                    ui.add_space(6.0);

                    let hits = found(&bar.entries, &bar.query);
                    if step != 0 && !hits.is_empty() {
                        bar.selected = (bar.selected as isize + step).rem_euclid(hits.len() as isize) as usize;
                    }
                    bar.selected = bar.selected.min(hits.len().saturating_sub(1));
                    if hits.is_empty() {
                        let (rect, _) = ui.allocate_exact_size(egui::vec2(ui.available_width(), ROW), egui::Sense::hover());
                        material::paint_label(ui, rect.left() + 14.0, rect.center().y, tr("Nothing found"), material::FONT_BODY, theme.subtext1, rect.width() - 28.0);
                    }
                    let height = (ROW * ROWS_SHOWN).min(screen.height() * 0.6);
                    let moved = ctx.input(|i| i.pointer.is_moving());
                    egui::ScrollArea::vertical().max_height(height).auto_shrink([false, true]).show(ui, |ui| {
                        for (nr, entry) in hits.iter().map(|i| &bar.entries[*i]).enumerate() {
                            let (rect, resp) = ui.allocate_exact_size(egui::vec2(ui.available_width(), ROW), egui::Sense::click());
                            // The list under a resting pointer may move; only a moving one picks
                            if resp.hovered() && moved {
                                bar.selected = nr;
                            }
                            let on = bar.selected == nr;
                            if on && step != 0 {
                                ui.scroll_to_rect(rect, None);
                            }
                            if resp.clicked() || on && enter {
                                go = Some(entry.go.clone());
                            }
                            if !ui.is_rect_visible(rect) {
                                continue;
                            }
                            if on {
                                ui.painter().rect_filled(rect, material::radius_md(), theme.tint(46));
                            }
                            let y = rect.center().y;
                            let color = if on { theme.text } else { theme.subtext0 };
                            material::paint_icon(ui.painter(), egui::pos2(rect.left() + 22.0, y), entry.icon, material::ICON_MD, if on { theme.mauve } else { color });
                            let side = entry.hint.as_deref().unwrap_or(&entry.detail);
                            let font = egui::FontId::proportional(material::FONT_CAPTION);
                            let side_w = ui.painter().layout_no_wrap(side.to_owned(), font, theme.subtext1).size().x.min(rect.width() * 0.45);
                            material::paint_label(ui, rect.right() - 14.0 - side_w, y, side, material::FONT_CAPTION, theme.subtext1, side_w + 1.0);
                            material::paint_label(ui, rect.left() + 44.0, y, &entry.label, material::FONT_BODY, color, rect.width() - 44.0 - side_w - 28.0);
                        }
                    });
                });
            });
        let rect = area.response.rect;
        material::popout(ctx, area.response.layer_id, rect.center_top(), 0.94, open);
        if !open {
            return;
        }
        ctx.memory_mut(|m| m.set_modal_layer(area.response.layer_id));
        if ctx.input(|i| i.pointer.any_pressed() && i.pointer.interact_pos().is_some_and(|p| !rect.contains(p))) {
            self.command_bar.open = false;
        }
        if let Some(go) = go {
            self.run_command(ctx, go);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(label: &str, detail: &str) -> Entry {
        Entry { icon: "", label: label.into(), detail: detail.into(), hint: None, go: Go::Settings(0) }
    }

    #[test]
    fn typing_finds_the_closest_name_first() {
        let all = [entry("Open in terminal", ""), entry("Renew", ""), entry("New folder", ""), entry("taxes", "/home/me/New York"), entry("Make a new tab", "")];
        let names = |q: &str| found(&all, q).into_iter().map(|i| all[i].label.as_str()).collect::<Vec<_>>();
        assert_eq!(names("new"), ["New folder", "Make a new tab", "Renew", "taxes"]);
        assert_eq!(names("FOLD new"), ["New folder"]);
        assert_eq!(names("term"), ["Open in terminal"]);
        assert!(names("zzz").is_empty());
        assert_eq!(names("  ").len(), all.len());
    }

    #[test]
    fn only_what_has_a_use_is_listed_and_an_action_runs_as_its_key_does() {
        let work = std::env::temp_dir().join(format!("eclipse_command_bar_{}", std::process::id()));
        std::fs::create_dir_all(work.join("in")).unwrap();
        let ctx = egui::Context::default();
        let mut app = EclipseApp::new(work.join("in"), ShellTheme::default(), Settings::default(), &ctx);
        app.open_command_bar();
        let runs = |app: &EclipseApp, a| app.command_bar.entries.iter().any(|e| e.go == Go::Run(a));
        assert!(runs(&app, Action::NewFolder) && runs(&app, Action::ParentFolder));
        for idle in [Action::Trash, Action::DeleteForever, Action::Back, Action::CopyAcross, Action::CommandBar] {
            assert!(!runs(&app, idle), "{idle:?} has nothing to do here");
        }
        app.run_command(&ctx, Go::Run(Action::ParentFolder));
        assert!(!app.command_bar.open);
        assert!(app.is_act_pressed(&ctx, Action::ParentFolder) && !app.is_act_pressed(&ctx, Action::Trash));
        ctx.run_ui(egui::RawInput::default(), |ui| app.handle_keyboard_inputs(ui.ctx())).textures_delta.clear();
        assert_eq!(app.current_path, work.canonicalize().unwrap());
        assert!(!app.is_act_pressed(&ctx, Action::ParentFolder), "it runs once");
        let _ = std::fs::remove_dir_all(&work);
    }
}
