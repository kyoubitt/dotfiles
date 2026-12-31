//! The terminal along the bottom of the window: the user's own shell, drawn here and run by
//! `alacritty_terminal`. It goes along with the folder on show, and the other way round.
//!
//! Eclipse types a `cd` for that, so it has to be sure that nothing else would read it: not a
//! program, not a question the shell asks ("delete all files?"), not the rest of a command. See `Prompt`.
use std::io;
use std::os::fd::{AsRawFd, OwnedFd};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::{Duration, Instant};

use alacritty_terminal::event::{Event, EventListener, WindowSize};
use alacritty_terminal::event_loop::{EventLoop, EventLoopSender, Msg};
use alacritty_terminal::grid::{Dimensions, Scroll};
use alacritty_terminal::index::{Column, Point, Side};
use alacritty_terminal::selection::{Selection, SelectionType};
use alacritty_terminal::sync::FairMutex;
use alacritty_terminal::term::cell::Flags;
use alacritty_terminal::term::{Config, Term, TermMode, viewport_to_point};
use alacritty_terminal::tty;
use alacritty_terminal::vte::ansi::{Color, CursorShape, NamedColor, Rgb};

use super::*;

const FONT_SIZE: f32 = 15.0;
const HEIGHT_MIN: f32 = 110.0;
const PAD: egui::Vec2 = egui::vec2(12.0, 9.0);
/// The strip above the card that resizes it.
const GRIP: f32 = 8.0;
/// Time for the shell to take in an Enter or Ctrl+C before what it says about itself is believed.
const SETTLE: Duration = Duration::from_millis(300);
/// How long a `cd` may take before Eclipse stops waiting for it.
const CD_WAIT: Duration = Duration::from_millis(1500);

/// The sixteen colours programs pick from, and what is used where they pick none.
#[derive(Clone, Copy, PartialEq)]
pub(super) struct Palette {
    pub(super) ansi: [Color32; 16],
    text: Color32,
    back: Color32,
    cursor: Color32,
}

use egui::Color32;

impl Palette {
    fn indexed(&self, i: usize) -> Color32 {
        match i {
            0..=15 => self.ansi[i],
            16..=231 => {
                let level = |n: usize| if n == 0 { 0 } else { 55 + 40 * n as u8 };
                let i = i - 16;
                Color32::from_rgb(level(i / 36), level(i / 6 % 6), level(i % 6))
            }
            232..=255 => Color32::from_gray(8 + 10 * (i - 232) as u8),
            i if i == NamedColor::Background as usize => self.back,
            i if i == NamedColor::Cursor as usize => self.cursor,
            i if (NamedColor::DimBlack as usize..=NamedColor::DimWhite as usize).contains(&i) => self.ansi[i - NamedColor::DimBlack as usize].gamma_multiply(0.7),
            i if i == NamedColor::DimForeground as usize => self.text.gamma_multiply(0.7),
            _ => self.text,
        }
    }
}

/// What the terminal's own thread reports to.
#[derive(Clone)]
struct Ears {
    ctx: egui::Context,
    news: mpsc::Sender<Event>,
    out: Arc<OnceLock<EventLoopSender>>,
    palette: Arc<Mutex<Palette>>,
    size: Arc<Mutex<WindowSize>>,
}

impl EventListener for Ears {
    fn send_event(&self, event: Event) {
        let answer = match event {
            Event::PtyWrite(text) => text,
            Event::ColorRequest(i, answer) => {
                let color = self.palette.lock().unwrap().indexed(i);
                answer(Rgb { r: color.r(), g: color.g(), b: color.b() })
            }
            Event::TextAreaSizeRequest(answer) => answer(*self.size.lock().unwrap()),
            Event::ClipboardStore(..) | Event::Exit | Event::ChildExit(_) => {
                let _ = self.news.send(event);
                self.ctx.request_repaint();
                return;
            }
            Event::Wakeup => {
                self.ctx.request_repaint();
                return;
            }
            _ => return,
        };
        if let Some(out) = self.out.get() {
            let _ = out.send(Msg::Input(answer.into_bytes().into()));
        }
    }
}

/// What is known of the shell's input line from the keys that went to it.
struct Prompt {
    /// Typed since the last Enter; `None` once a key did something that can't be told from here,
    /// such as Tab or a walk through the history.
    typed: Option<String>,
    /// It is a new command that is waited for, not the rest of one that goes on over several lines.
    fresh: bool,
    settled: Instant,
}

impl Prompt {
    fn new() -> Self {
        Self { typed: Some(String::new()), fresh: true, settled: Instant::now() }
    }

    fn key(&mut self, bytes: &[u8]) {
        match bytes {
            b"\r" => {
                self.fresh = self.fresh && self.typed.as_deref().is_some_and(is_whole);
                self.typed = Some(String::new());
                self.settled = Instant::now() + SETTLE;
            }
            // Ctrl+C drops the line, and all lines before it that belong to the same command
            b"\x03" => *self = Self { settled: Instant::now() + SETTLE, ..Self::new() },
            _ => match (std::str::from_utf8(bytes), &mut self.typed) {
                (Ok(text), Some(typed)) if !text.chars().any(char::is_control) => typed.push_str(text),
                _ => self.typed = None,
            },
        }
    }

    fn is_empty(&self) -> bool {
        self.typed.as_deref() == Some("")
    }
}

/// Whether a line is surely a command of its own, that the shell doesn't want more lines for.
fn is_whole(line: &str) -> bool {
    const OPENS: [&str; 14] = ["for", "while", "until", "if", "case", "select", "function", "repeat", "foreach", "do", "then", "else", "begin", "switch"];
    line.chars().all(|c| c.is_alphanumeric() || " ._/~:=+,@%-".contains(c)) && !line.split(' ').any(|word| OPENS.contains(&word))
}

/// The line that takes a shell to `folder`; `None` for a name that can't be typed.
fn cd_line(folder: &Path) -> Option<String> {
    let path = folder.to_str().filter(|p| !p.chars().any(char::is_control))?;
    // Pasted, so the shell's own handling of quotes stays out of it; the space keeps it out of the history
    Some(format!("\x1b[200~ cd '{}'\x1b[201~\r", path.replace('\'', r"'\''")))
}

struct Session {
    term: Arc<FairMutex<Term<Ears>>>,
    out: EventLoopSender,
    news: mpsc::Receiver<Event>,
    palette: Arc<Mutex<Palette>>,
    size: Arc<Mutex<WindowSize>>,
    pty: OwnedFd,
    shell: i32,
    prompt: Prompt,
    /// The shell's folder as last seen.
    folder: Option<PathBuf>,
    /// The folder it should go to, and the one it was told to go to.
    wanted: Option<PathBuf>,
    asked: Option<(PathBuf, Instant)>,
    /// Size of the grid to come, since when.
    resize: Option<((usize, usize), Instant)>,
    scrolled: f32,
}

impl Drop for Session {
    fn drop(&mut self) {
        let _ = self.out.send(Msg::Shutdown);
    }
}

struct Grid(usize, usize);

impl Dimensions for Grid {
    fn total_lines(&self) -> usize {
        self.1
    }
    fn screen_lines(&self) -> usize {
        self.1
    }
    fn columns(&self) -> usize {
        self.0
    }
}

fn window_size((cols, rows): (usize, usize), cell: egui::Vec2) -> WindowSize {
    WindowSize { num_lines: rows as u16, num_cols: cols as u16, cell_width: cell.x.round() as u16, cell_height: cell.y.round() as u16 }
}

impl Session {
    fn start(ctx: &egui::Context, folder: &Path, shell: Option<tty::Shell>, palette: Palette, grid: (usize, usize), cell: egui::Vec2) -> io::Result<Self> {
        let size = window_size(grid, cell);
        let env = [("TERM", "xterm-256color"), ("COLORTERM", "truecolor"), ("TERM_PROGRAM", "eclipse")].map(|(k, v)| (k.to_owned(), v.to_owned())).into();
        let pty = tty::new(&tty::Options { shell, working_directory: Some(folder.to_path_buf()), drain_on_exit: true, env }, size, 0)?;
        let (shell, handle) = (pty.child().id() as i32, OwnedFd::from(pty.file().try_clone()?));
        let (tx, news) = mpsc::channel();
        let (palette, size) = (Arc::new(Mutex::new(palette)), Arc::new(Mutex::new(size)));
        let ears = Ears { ctx: ctx.clone(), news: tx, out: Default::default(), palette: palette.clone(), size: size.clone() };
        let term = Arc::new(FairMutex::new(Term::new(Config::default(), &Grid(grid.0, grid.1), ears.clone())));
        let io_loop = EventLoop::new(term.clone(), ears.clone(), pty, true, false)?;
        let out = io_loop.channel();
        let _ = ears.out.set(out.clone());
        io_loop.spawn();
        Ok(Self { term, out, news, palette, size, pty: handle, shell, prompt: Prompt::new(), folder: folder.canonicalize().ok(), wanted: None, asked: None, resize: None, scrolled: 0.0 })
    }

    fn send(&self, bytes: impl Into<Vec<u8>>) {
        let bytes = bytes.into();
        if !bytes.is_empty() {
            let _ = self.out.send(Msg::Input(bytes.into()));
        }
    }

    /// Send what the user typed.
    fn type_in(&mut self, bytes: &[u8]) {
        // What a program reads says nothing about the shell's line
        if self.program().is_none() {
            self.prompt.key(bytes);
        }
        let mut term = self.term.lock();
        term.selection = None;
        term.scroll_display(Scroll::Bottom);
        drop(term);
        self.send(bytes);
    }

    fn paste(&mut self, text: &str) {
        // A pasted "end of paste" would let the rest run as typed
        let text = text.replace("\x1b[201~", "").replace("\r\n", "\r").replace('\n', "\r");
        if text.is_empty() {
            return;
        }
        let marked = self.term.lock().mode().contains(TermMode::BRACKETED_PASTE);
        let text = if marked { format!("\x1b[200~{text}\x1b[201~") } else { text };
        self.type_in(text.as_bytes());
        if self.program().is_none() {
            self.prompt.typed = None;
        }
    }

    /// The program in front of the shell, if one runs.
    fn program(&self) -> Option<i32> {
        // SAFETY: `pty` is open for as long as `self` lives
        let front = unsafe { libc::tcgetpgrp(self.pty.as_raw_fd()) };
        (front > 0 && front != self.shell).then_some(front)
    }

    fn program_name(&self) -> Option<String> {
        let name = std::fs::read_to_string(format!("/proc/{}/comm", self.program()?)).unwrap_or_default();
        Some(name.trim().to_owned())
    }

    /// Whether the shell has its line editor open. Shells turn marked pastes on for exactly that
    /// long, and off again while a command runs or a question of their own waits for a key.
    fn edits_line(&self) -> bool {
        self.program().is_none() && Instant::now() >= self.prompt.settled && self.term.lock().mode().contains(TermMode::BRACKETED_PASTE)
    }

    /// Take the shell to the folder it should be in, once that is safe. Returns when to look again.
    fn follow(&mut self) -> Option<Duration> {
        let folder = self.wanted.clone()?;
        if self.program().is_some() || !self.prompt.is_empty() || self.folder.as_ref() == Some(&folder) {
            self.wanted = None;
            return None;
        }
        if self.asked.as_ref().is_some_and(|(_, since)| since.elapsed() < CD_WAIT) || !self.edits_line() {
            return Some(Duration::from_millis(80));
        }
        if !self.prompt.fresh {
            // It may be waiting for the rest of a command: let go of that first
            self.prompt.key(b"\x03");
            self.send(*b"\x03");
            return Some(SETTLE);
        }
        self.wanted = None;
        if let Some(line) = cd_line(&folder) {
            self.prompt.settled = Instant::now() + SETTLE;
            self.asked = Some((folder, Instant::now()));
            self.send(line);
        }
        None
    }

    /// The folder the user took the shell to, when that is news.
    fn moved(&mut self) -> Option<PathBuf> {
        let folder = std::fs::read_link(format!("/proc/{}/cwd", self.shell)).ok()?;
        if self.folder.as_ref() == Some(&folder) {
            return None;
        }
        self.folder = Some(folder.clone());
        let ours = self.asked.take_if(|(asked, _)| *asked == folder).is_some();
        (!ours && folder.is_dir()).then_some(folder)
    }

    fn set_grid(&mut self, grid: (usize, usize), cell: egui::Vec2) {
        let size = window_size(grid, cell);
        *self.size.lock().unwrap() = size;
        self.term.lock().resize(Grid(grid.0, grid.1));
        let _ = self.out.send(Msg::Resize(size));
    }
}

/// What a terminal sends for a key that types no text.
fn key_bytes(key: egui::Key, mods: egui::Modifiers, app_cursor: bool) -> Option<Vec<u8>> {
    use egui::Key as K;
    let held = 1 + u8::from(mods.shift) + 2 * u8::from(mods.alt) + 4 * u8::from(mods.ctrl);
    let letter = |c: char| if held > 1 { format!("\x1b[1;{held}{c}") } else if app_cursor { format!("\x1bO{c}") } else { format!("\x1b[{c}") };
    let function = |c: char| if held > 1 { format!("\x1b[1;{held}{c}") } else { format!("\x1bO{c}") };
    let number = |n: u8| if held > 1 { format!("\x1b[{n};{held}~") } else { format!("\x1b[{n}~") };
    let text = match key {
        K::ArrowUp => letter('A'),
        K::ArrowDown => letter('B'),
        K::ArrowRight => letter('C'),
        K::ArrowLeft => letter('D'),
        K::Home => letter('H'),
        K::End => letter('F'),
        K::Insert => number(2),
        K::Delete => number(3),
        K::PageUp => number(5),
        K::PageDown => number(6),
        K::F1 => function('P'),
        K::F2 => function('Q'),
        K::F3 => function('R'),
        K::F4 => function('S'),
        K::F5 => number(15),
        K::F6 => number(17),
        K::F7 => number(18),
        K::F8 => number(19),
        K::F9 => number(20),
        K::F10 => number(21),
        K::F11 => number(23),
        K::F12 => number(24),
        K::Tab if mods.shift => "\x1b[Z".to_owned(),
        _ => {
            let byte = match key {
                K::Enter => b'\r',
                K::Tab => b'\t',
                K::Escape => 0x1b,
                K::Backspace => if mods.ctrl { 0x08 } else { 0x7f },
                _ if !mods.ctrl => return None,
                K::Space => 0,
                K::OpenBracket => 0x1b,
                K::Backslash => 0x1c,
                K::CloseBracket => 0x1d,
                K::Slash | K::Minus => 0x1f,
                _ => match key.name().as_bytes() {
                    [c @ b'A'..=b'Z'] => c - b'@',
                    _ => return None,
                },
            };
            return Some(if mods.alt { vec![0x1b, byte] } else { vec![byte] });
        }
    };
    Some(text.into_bytes())
}

#[derive(Default)]
pub(super) struct TerminalPanel {
    pub(super) open: bool,
    session: Option<Session>,
    /// The keyboard goes to the terminal; asked for with `want_focus`.
    pub(super) focused: bool,
    want_focus: bool,
    palette: Option<(SerpantinumTheme, Palette)>,
    /// The folder on show the shell was last taken to.
    shown: Option<PathBuf>,
}

impl TerminalPanel {
    pub(super) fn running(&self) -> Option<String> {
        self.session.as_ref()?.program_name()
    }

    pub(super) fn end(&mut self) {
        *self = Self::default();
    }
}

fn widget_id() -> egui::Id {
    egui::Id::unique("terminal_view")
}

/// One stretch of text in one colour.
struct Run {
    at: (usize, usize),
    text: String,
    color: Color32,
}

impl EclipseApp {
    pub(super) fn toggle_terminal(&mut self, ctx: &egui::Context) {
        let open = !self.terminal.open;
        self.terminal.open = open;
        self.terminal.want_focus = open;
        self.terminal.shown = None;
        if open {
            crate::ui::fonts::load_terminal(ctx, self.settings.font.as_deref());
        } else {
            self.terminal.focused = false;
            ctx.memory_mut(|m| m.surrender_focus(widget_id()));
        }
    }

    /// Closing the window ends what runs in the terminal, so that is asked about first.
    pub(super) fn hold_for_terminal(&mut self, ctx: &egui::Context) -> bool {
        if !ctx.input(|i| i.viewport().close_requested()) {
            return false;
        }
        let Some(name) = self.terminal.running() else { return false };
        ctx.send_viewport_cmd(egui::ViewportCommand::CancelClose);
        self.dialog = Some(Dialog::Confirm {
            title: tr("Close Eclipse?").to_owned(),
            body: trf("{} is still running in the terminal and will be stopped.", &[&name]),
            confirm: tr("Close").to_owned(),
            action: ConfirmAction::EndTerminal,
        });
        true
    }

    /// The wallpaper changed: its colours may, even where the theme stays the same.
    pub(super) fn forget_terminal_palette(&mut self) {
        self.terminal.palette = None;
    }

    pub(super) fn terminal_palette(&mut self) -> Palette {
        if let Some((_, palette)) = self.terminal.palette.filter(|(theme, _)| *theme == self.theme) {
            return palette;
        }
        let theme = &self.theme;
        let palette = Palette { ansi: theme.terminal_colors(self.settings.theme == "system"), text: theme.text, back: theme.base.to_opaque(), cursor: theme.mauve };
        self.terminal.palette = Some((*theme, palette));
        palette
    }

    /// Where the terminal's folder and the one on show differ, the one that changed last wins.
    fn match_folders(&mut self, ctx: &egui::Context) {
        let Some(session) = &mut self.terminal.session else { return };
        if self.terminal.shown.as_ref() != Some(&self.current_path) {
            self.terminal.shown = Some(self.current_path.clone());
            if !is_virtual(&self.current_path) && !trash::contains(&self.current_path) && let Ok(folder) = self.current_path.canonicalize() {
                session.wanted = Some(folder);
            }
        }
        if let Some(again) = session.follow() {
            ctx.request_repaint_after(again);
        }
        if let Some(folder) = session.moved()
            && session.wanted.is_none()
            && self.current_path.canonicalize().ok().as_ref() != Some(&folder)
        {
            self.terminal.shown = Some(folder.clone());
            self.navigate_to(folder);
        }
    }

    pub(super) fn render_terminal(&mut self, ui: &mut egui::Ui) {
        let ctx = ui.ctx().clone();
        let t = material::animate_for(&ctx, egui::Id::unique("terminal_anim"), self.terminal.open, material::GLIDE);
        if t <= 0.001 {
            return;
        }
        let theme = self.theme;
        let height = self.settings.terminal_height.clamp(HEIGHT_MIN, (ui.available_height() * 0.75).max(HEIGHT_MIN));
        chrome::terminal_panel(ui, "terminal_panel", height * t, &theme, |ui| {
            ui.set_opacity(t);
            let full = egui::Rect::from_min_size(ui.max_rect().min, egui::vec2(ui.max_rect().width(), height));
            let grip = full.with_max_y(full.top() + GRIP);
            let card = full.with_min_y(grip.bottom());
            ui.painter().rect_filled(card, material::radius_container(), glass::film(&theme).gamma_multiply(0.75));

            let pull = ui.interact(grip, egui::Id::unique("terminal_grip"), egui::Sense::drag()).on_hover_and_drag_cursor(egui::CursorIcon::ResizeVertical);
            let lit = material::animate(&ctx, pull.id, pull.hovered() || pull.dragged());
            let handle = egui::Rect::from_center_size(grip.center(), egui::vec2(48.0, 4.0));
            ui.painter().rect_filled(handle, material::full(handle), theme.with_alpha(theme.text, 90).gamma_multiply(lit));
            if pull.dragged() {
                self.settings.terminal_height = (height - pull.drag_delta().y).max(HEIGHT_MIN);
            }
            if pull.drag_stopped() {
                self.persist_settings();
            }
            self.terminal_view(ui, card);
        });
    }

    fn terminal_view(&mut self, ui: &mut egui::Ui, card: egui::Rect) {
        let ctx = ui.ctx().clone();
        let palette = self.terminal_palette();
        let font = egui::FontId::new(FONT_SIZE, egui::FontFamily::Name(crate::ui::fonts::TERMINAL.into()));
        let cell = ui.fonts_mut(|f| egui::vec2(f.glyph_width(&font, 'M'), f.row_height(&font).ceil()));
        let area = card.shrink2(PAD);
        let grid = (((area.width() / cell.x) as usize).max(2), ((area.height() / cell.y) as usize).max(1));

        if self.terminal.session.is_none() && self.terminal.open {
            let folder = if self.current_path.is_dir() { self.current_path.clone() } else { dirs::home_dir().unwrap_or_else(|| "/".into()) };
            match Session::start(&ctx, &folder, None, palette, grid, cell) {
                Ok(session) => self.terminal.session = Some(session),
                Err(err) => {
                    self.terminal.open = false;
                    self.set_toast(trf("Couldn't start a terminal: {}", &[&err.to_string()]));
                    return;
                }
            }
        }
        let mut ended = false;
        if let Some(session) = &self.terminal.session {
            while let Ok(event) = session.news.try_recv() {
                match event {
                    Event::ClipboardStore(_, text) => ctx.copy_text(text),
                    _ => ended = true,
                }
            }
        }
        if ended {
            // `exit` closes the panel, and the next F4 starts anew
            self.terminal.end();
            ctx.memory_mut(|m| m.surrender_focus(widget_id()));
            return;
        }
        if self.terminal.open {
            self.match_folders(&ctx);
        }

        let id = widget_id();
        let resp = ui.interact(card, id, egui::Sense::click_and_drag()).on_hover_cursor(egui::CursorIcon::Text);
        if std::mem::take(&mut self.terminal.want_focus) || ctx.input(|i| i.pointer.any_pressed()) && resp.contains_pointer() {
            resp.request_focus();
        } else if ctx.input(|i| i.pointer.any_pressed()) && !resp.contains_pointer() {
            resp.surrender_focus();
        }
        // What lies on top has the keyboard first
        let covered = self.dialog.is_some() || self.menu.is_some() || self.command_bar.open || self.jobs_popover || self.glyph_picker.is_some() || self.color_picker.is_some();
        let focused = resp.has_focus() && self.terminal.open && !covered;
        self.terminal.focused = focused;
        if focused {
            ctx.memory_mut(|m| m.set_focus_lock_filter(id, egui::EventFilter { tab: true, horizontal_arrows: true, vertical_arrows: true, escape: true }));
            self.terminal_keys(&ctx, grid.1);
        }
        let Some(session) = &mut self.terminal.session else { return };
        *session.palette.lock().unwrap() = palette;

        // A shell draws its line again at every size, so it only hears of the one the panel comes to rest at
        let now = *session.size.lock().unwrap();
        let now = (now.num_cols as usize, now.num_lines as usize);
        if grid == now {
            session.resize = None;
        } else if session.resize.is_none_or(|(to, _)| to != grid) {
            session.resize = Some((grid, Instant::now()));
            ctx.request_repaint_after(Duration::from_millis(130));
        } else if session.resize.is_some_and(|(_, since)| since.elapsed() > Duration::from_millis(120)) {
            session.resize = None;
            session.set_grid(grid, cell);
        } else {
            ctx.request_repaint_after(Duration::from_millis(130));
        }

        terminal_mouse(session, &ctx, &resp, area, cell);
        draw(ui, session, &palette, &self.theme, &font, area, cell, focused);

        let close = egui::Rect::from_center_size(egui::pos2(card.right() - 18.0, card.top() + 18.0), egui::Vec2::splat(24.0));
        let near = material::animate(&ctx, id.with("near"), ui.rect_contains_pointer(card));
        if near > 0.01 {
            let over = ui.interact(close, id.with("close"), egui::Sense::click()).on_hover_cursor(egui::CursorIcon::Default).on_hover_text(tr("Hide the terminal"));
            let fill = if over.hovered() { self.theme.surface2 } else { self.theme.surface1 };
            ui.painter().rect_filled(close, glass::round(close), fill.to_opaque().gamma_multiply(near));
            material::paint_icon(ui.painter(), close.center(), icons::CLOSE, material::ICON_XS, self.theme.text.gamma_multiply(near));
            if over.clicked() {
                self.toggle_terminal(&ctx);
            }
        }
    }

    fn terminal_keys(&mut self, ctx: &egui::Context, page: usize) {
        let events = ctx.input(|i| i.events.clone());
        let alt = ctx.input(|i| i.modifiers.alt);
        for event in events {
            let pasted = match &event {
                egui::Event::Key { key, pressed: true, modifiers: m, .. } => *key == egui::Key::Paste || (*key == egui::Key::V && m.ctrl && m.shift) || (*key == egui::Key::Insert && m.shift),
                _ => false,
            };
            let text = if pasted { self.system_text() } else { None };
            // The key that hides the panel is Eclipse's
            let hides = self.is_act_pressed(ctx, crate::keymap::Action::Terminal);
            let Some(session) = &mut self.terminal.session else { return };
            match event {
                _ if pasted => session.paste(&text.unwrap_or_default()),
                egui::Event::Text(text) | egui::Event::Ime(egui::ImeEvent::Commit(text)) => {
                    let text = if alt { format!("\x1b{text}") } else { text };
                    session.type_in(text.as_bytes());
                }
                egui::Event::Key { key, pressed: true, modifiers, .. } => {
                    use egui::Key as K;
                    if key == K::Copy || key == K::C && modifiers.ctrl && modifiers.shift {
                        if let Some(text) = session.term.lock().selection_to_string().filter(|t| !t.is_empty()) {
                            ctx.copy_text(text);
                        }
                        continue;
                    }
                    let scroll = match key {
                        K::PageUp => Some(Scroll::Delta(page as i32 - 1)),
                        K::PageDown => Some(Scroll::Delta(1 - page as i32)),
                        K::Home => Some(Scroll::Top),
                        K::End => Some(Scroll::Bottom),
                        _ => None,
                    };
                    let mode = *session.term.lock().mode();
                    if let Some(scroll) = scroll.filter(|_| modifiers.shift && !mode.contains(TermMode::ALT_SCREEN)) {
                        session.term.lock().scroll_display(scroll);
                    } else if !hides && let Some(bytes) = key_bytes(key, modifiers, mode.contains(TermMode::APP_CURSOR)) {
                        session.type_in(&bytes);
                    }
                }
                _ => {}
            }
        }
    }
}

/// Selecting, scrolling, and what programs that use the mouse want to know.
fn terminal_mouse(session: &mut Session, ctx: &egui::Context, resp: &egui::Response, area: egui::Rect, cell: egui::Vec2) {
    let (pos, shift, wheel) = ctx.input(|i| (i.pointer.latest_pos(), i.modifiers.shift, i.smooth_scroll_delta().y));
    let Some(pos) = pos else { return };
    let mut term = session.term.lock();
    let mode = *term.mode();
    let offset = term.grid().display_offset();
    let place = |pos: egui::Pos2| {
        let col = ((pos.x - area.left()) / cell.x).max(0.0);
        let row = (((pos.y - area.top()) / cell.y).max(0.0) as usize).min(term.screen_lines() - 1);
        let side = if col.fract() > 0.5 || col as usize >= term.columns() { Side::Right } else { Side::Left };
        (Point::new(row, Column((col as usize).min(term.columns() - 1))), side)
    };
    let (at, side) = place(pos);
    let point = viewport_to_point(offset, at);
    let told = mode.intersects(TermMode::MOUSE_MODE) && mode.contains(TermMode::SGR_MOUSE) && !shift;
    let mut say = Vec::new();
    let report = |button: u8, down: bool| format!("\x1b[<{button};{};{}{}", at.column.0 + 1, at.line + 1, if down { 'M' } else { 'm' });
    if told {
        for (nr, button) in [egui::PointerButton::Primary, egui::PointerButton::Middle, egui::PointerButton::Secondary].into_iter().enumerate() {
            let (down, up) = ctx.input(|i| (i.pointer.button_pressed(button), i.pointer.button_released(button)));
            if down && resp.contains_pointer() {
                say.push(report(nr as u8, true));
            } else if up && (resp.contains_pointer() || resp.drag_stopped()) {
                say.push(report(nr as u8, false));
            } else if resp.dragged_by(button) && resp.drag_delta() != egui::Vec2::ZERO && mode.intersects(TermMode::MOUSE_DRAG | TermMode::MOUSE_MOTION) {
                say.push(report(32 + nr as u8, true));
            }
        }
    } else if resp.triple_clicked() || resp.double_clicked() {
        let kind = if resp.triple_clicked() { SelectionType::Lines } else { SelectionType::Semantic };
        term.selection = Some(Selection::new(kind, point, side));
    } else if resp.drag_started_by(egui::PointerButton::Primary) {
        let (from, side) = place(ctx.input(|i| i.pointer.press_origin()).unwrap_or(pos));
        term.selection = Some(Selection::new(SelectionType::Simple, viewport_to_point(offset, from), side));
    } else if resp.clicked() {
        term.selection = None;
    }
    if !told && resp.dragged_by(egui::PointerButton::Primary) && let Some(selection) = &mut term.selection {
        selection.update(point, side);
    }

    if resp.contains_pointer() && wheel != 0.0 {
        session.scrolled += wheel / cell.y;
        let lines = session.scrolled.trunc();
        session.scrolled -= lines;
        let (count, up) = (lines.abs() as usize, lines > 0.0);
        if told {
            say.extend((0..count).map(|_| report(if up { 64 } else { 65 }, true)));
        } else if mode.contains(TermMode::ALT_SCREEN | TermMode::ALTERNATE_SCROLL) {
            let arrow = key_bytes(if up { egui::Key::ArrowUp } else { egui::Key::ArrowDown }, egui::Modifiers::NONE, mode.contains(TermMode::APP_CURSOR));
            say.extend((0..count).filter_map(|_| String::from_utf8(arrow.clone()?).ok()));
        } else if count > 0 {
            term.scroll_display(Scroll::Delta(lines as i32));
        }
    }
    drop(term);
    session.send(say.concat());
}

#[allow(clippy::too_many_arguments)]
fn draw(ui: &egui::Ui, session: &Session, palette: &Palette, theme: &SerpantinumTheme, font: &egui::FontId, area: egui::Rect, cell: egui::Vec2, focused: bool) {
    let painter = ui.painter().with_clip_rect(area.expand(3.0).intersect(ui.clip_rect()));
    let spot = |row: usize, col: usize| area.min + egui::vec2(col as f32 * cell.x, row as f32 * cell.y);
    let block = |row: usize, col: usize, wide: usize| material::snap(&painter, egui::Rect::from_min_size(spot(row, col), egui::vec2(cell.x * wide as f32, cell.y)));
    let mut runs: Vec<Run> = Vec::new();
    let mut fills: Vec<(egui::Rect, Color32)> = Vec::new();
    let mut lines: Vec<(egui::Rect, Color32)> = Vec::new();
    let mut cursor = None;
    {
        let term = session.term.lock();
        let content = term.renderable_content();
        let color = |c: Color, bold: bool| {
            let i = match c {
                Color::Spec(rgb) => return Color32::from_rgb(rgb.r, rgb.g, rgb.b),
                Color::Named(name) if bold => name.to_bright() as usize,
                Color::Named(name) => name as usize,
                Color::Indexed(i) => i as usize,
            };
            content.colors[i].map_or_else(|| palette.indexed(i), |rgb| Color32::from_rgb(rgb.r, rgb.g, rgb.b))
        };
        let at = content.cursor;
        for item in content.display_iter {
            let row = (item.point.line.0 + content.display_offset as i32) as usize;
            let col = item.point.column.0;
            let flags = item.flags;
            if flags.intersects(Flags::WIDE_CHAR_SPACER | Flags::LEADING_WIDE_CHAR_SPACER) {
                continue;
            }
            let wide = if flags.contains(Flags::WIDE_CHAR) { 2 } else { 1 };
            let mut fg = color(item.fg, flags.contains(Flags::BOLD));
            let mut bg = (item.bg != Color::Named(NamedColor::Background)).then(|| color(item.bg, false));
            if flags.contains(Flags::DIM) {
                fg = fg.gamma_multiply(0.66);
            }
            if flags.contains(Flags::INVERSE) {
                (fg, bg) = (bg.unwrap_or(palette.back), Some(fg));
            }
            if content.selection.is_some_and(|s| s.contains(item.point)) {
                bg = Some(theme.tint(110));
            }
            if item.point == at.point && at.shape != CursorShape::Hidden {
                cursor = Some((block(row, col, wide), at.shape));
                if focused && at.shape == CursorShape::Block {
                    (fg, bg) = (palette.back, None);
                }
            }
            if let Some(bg) = bg {
                let rect = block(row, col, wide);
                match fills.last_mut() {
                    Some((last, color)) if *color == bg && last.right() == rect.left() && last.top() == rect.top() => last.max.x = rect.right(),
                    _ => fills.push((rect, bg)),
                }
            }
            if flags.intersects(Flags::ALL_UNDERLINES) {
                let rect = block(row, col, wide);
                lines.push((rect.with_min_y(rect.bottom() - 2.0).with_max_y(rect.bottom() - 1.0), fg));
            }
            if flags.contains(Flags::STRIKEOUT) {
                let rect = block(row, col, wide);
                lines.push((egui::Rect::from_center_size(rect.center(), egui::vec2(rect.width(), 1.0)), fg));
            }
            if item.c == ' ' || item.c == '\t' || flags.contains(Flags::HIDDEN) {
                continue;
            }
            // Letters keep their place in the grid by themselves; other signs may come from a font
            // of another width, so each is put where it belongs
            let joins = item.c.is_ascii() && item.zerowidth().is_none();
            match runs.last_mut() {
                Some(run) if joins && run.color == fg && run.at.0 == row && run.at.1 + run.text.len() == col && run.text.is_ascii() => run.text.push(item.c),
                _ => runs.push(Run { at: (row, col), text: std::iter::once(item.c).chain(item.zerowidth().into_iter().flatten().copied()).collect(), color: fg }),
            }
        }
    }
    for (rect, color) in fills {
        painter.rect_filled(rect, 0, color);
    }
    if let Some((rect, shape)) = cursor {
        match shape {
            _ if !focused => _ = painter.rect_stroke(rect, 2, egui::Stroke::new(1.0, palette.cursor), egui::StrokeKind::Inside),
            CursorShape::Beam => _ = painter.rect_filled(rect.with_max_x(rect.left() + 2.0), 1, palette.cursor),
            CursorShape::Underline => _ = painter.rect_filled(rect.with_min_y(rect.bottom() - 2.0), 0, palette.cursor),
            _ => _ = painter.rect_filled(rect, 2, palette.cursor),
        }
    }
    for run in runs {
        painter.text(spot(run.at.0, run.at.1), egui::Align2::LEFT_TOP, run.text, font.clone(), run.color);
    }
    for (rect, color) in lines {
        painter.rect_filled(rect, 0, color);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_line_is_only_whole_when_that_is_certain() {
        for whole in ["", "ls -la", "cd ~/Pictures", "git push origin main"] {
            assert!(is_whole(whole), "{whole}");
        }
        for open in ["echo 'a", "rm -rf \\", "cat <<END", "for f in a b", "ls | ", "make &&", "(", "rm *"] {
            assert!(!is_whole(open), "{open}");
        }
        let mut prompt = Prompt::new();
        prompt.key(b"l");
        prompt.key(b"s");
        assert!(!prompt.is_empty());
        prompt.key(b"\r");
        assert!(prompt.is_empty() && prompt.fresh);
        // From the history: anything might be on the line
        prompt.key(b"\x1b[A");
        assert!(!prompt.is_empty());
        prompt.key(b"\r");
        assert!(prompt.is_empty() && !prompt.fresh);
        prompt.key(b"ls");
        prompt.key(b"\r");
        assert!(!prompt.fresh, "a second line does not make it a new command");
        prompt.key(b"\x03");
        assert!(prompt.is_empty() && prompt.fresh);
    }

    #[test]
    fn keys_become_what_programs_expect() {
        use egui::{Key, Modifiers};
        let none = Modifiers::NONE;
        let ctrl = Modifiers { ctrl: true, command: true, ..none };
        assert_eq!(key_bytes(Key::ArrowUp, none, false).unwrap(), b"\x1b[A");
        assert_eq!(key_bytes(Key::ArrowUp, none, true).unwrap(), b"\x1bOA");
        assert_eq!(key_bytes(Key::ArrowLeft, ctrl, true).unwrap(), b"\x1b[1;5D");
        assert_eq!(key_bytes(Key::C, ctrl, false).unwrap(), b"\x03");
        assert_eq!(key_bytes(Key::Delete, none, false).unwrap(), b"\x1b[3~");
        assert_eq!(key_bytes(Key::Tab, Modifiers::SHIFT, false).unwrap(), b"\x1b[Z");
        assert_eq!(key_bytes(Key::A, none, false), None, "that comes as text");
        assert_eq!(cd_line(Path::new("/a\nb")), None);
    }

    fn until(what: &str, mut done: impl FnMut() -> bool) {
        let since = Instant::now();
        while !done() {
            assert!(since.elapsed() < Duration::from_secs(10), "waited for {what}");
            std::thread::sleep(Duration::from_millis(20));
        }
    }

    #[test]
    fn the_shell_follows_only_when_nothing_else_would_read_it() {
        let work = std::env::temp_dir().join(format!("eclipse_terminal_{}", std::process::id()));
        let odd = work.join("it's a \"new\" $HOME `ü` folder");
        std::fs::create_dir_all(&odd).unwrap();
        std::fs::create_dir_all(work.join("b")).unwrap();
        let work = work.canonicalize().unwrap();
        let odd = work.join(odd.file_name().unwrap());
        let palette = Palette { ansi: [Color32::RED; 16], text: Color32::WHITE, back: Color32::BLACK, cursor: Color32::WHITE };
        let shells = [("bash", vec!["--norc", "--noprofile", "-i"]), ("zsh", vec!["-f", "-i"])];
        let mut tried = 0;
        for (program, args) in shells {
            if !Path::new("/usr/bin").join(program).exists() {
                continue;
            }
            tried += 1;
            let shell = tty::Shell::new(program.to_owned(), args.into_iter().map(str::to_owned).collect());
            let mut s = Session::start(&egui::Context::default(), &work, Some(shell), palette, (80, 12), egui::vec2(8.0, 16.0)).unwrap();
            let there = |s: &Session| std::fs::read_link(format!("/proc/{}/cwd", s.shell)).unwrap();
            let screen = |s: &Session| {
                let term = s.term.lock();
                term.bounds_to_string(viewport_to_point(0, Point::new(0, Column(0))), viewport_to_point(0, Point::new(11, Column(79))))
            };
            until("the first prompt", || s.edits_line());

            // Quotes, spaces and signs of the shell in the name
            s.wanted = Some(odd.clone());
            until("the odd folder", || { s.follow(); there(&s) == odd });
            assert_eq!(s.moved(), None, "Eclipse took it there itself");
            until("the next prompt", || s.edits_line());

            // The user's own cd is news
            s.type_in(b"cd ../b");
            s.wanted = Some(work.clone());
            assert_eq!((s.follow(), s.wanted.clone()), (None, None), "{program}: a line is being typed");
            s.type_in(b"\r");
            until("b", || there(&s) == work.join("b"));
            assert_eq!(s.moved(), Some(work.join("b")));

            // The rest of a command is waited for: that is dropped, never completed
            until("a prompt", || s.edits_line());
            s.type_in(b"touch wrong \\");
            s.type_in(b"\r");
            s.wanted = Some(work.clone());
            until("the parent", || { s.follow(); there(&s) == work });
            assert!(!work.join("b/wrong").exists() && !work.join("wrong").exists(), "{program}: half a command ran");
            s.moved();

            // A program has the keyboard
            until("a prompt", || s.edits_line());
            s.type_in(b"cat");
            s.type_in(b"\r");
            until("cat", || s.program_name().as_deref() == Some("cat"));
            s.wanted = Some(odd.clone());
            assert_eq!((s.follow(), s.wanted.clone()), (None, None));
            std::thread::sleep(Duration::from_millis(100));
            assert!(!screen(&s).ends_with("folder'"), "{program}: {}", screen(&s));
            s.type_in(b"\x03");
            until("cat to end", || s.program().is_none());

            // So has a question of the shell's own
            until("a prompt", || s.edits_line());
            s.type_in(b"read answer");
            s.type_in(b"\r");
            std::thread::sleep(SETTLE + Duration::from_millis(200));
            s.wanted = Some(odd.clone());
            assert!(s.follow().is_some() && !s.edits_line(), "{program}: it reads an answer");
            assert_eq!(there(&s), work);
        }
        assert!(tried > 0, "no shell to try");
        let _ = std::fs::remove_dir_all(&work);
    }
}
