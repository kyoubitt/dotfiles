//! Draws the terminal version: the folder above, the open folder, a preview, and one line below.
use eframe::egui::Color32;
use ratatui::Frame;
use ratatui::layout::{Constraint, Layout, Position, Rect};
use ratatui::style::{Color, Modifier, Style};
use ratatui::text::{Line as Row, Span};
use ratatui::widgets::{Block, BorderType, Clear, Paragraph};

use super::preview::What;
use super::state::{App, Ask, Line, Spots};
use crate::fs::file_item::{self, FileItem, FileType};
use crate::fs::scanner::{SortBy, SortOrder};
use crate::i18n::{tr, trf};
use crate::ui::icons;
use crate::ui::theme::SerpantinumTheme;

/// The colours in use. Text and background stay the terminal's own, see-through or not.
pub struct Ink {
    accent: Color,
    /// Text on a row filled with the accent.
    on_accent: Color,
    line: Color,
    red: Color,
    green: Color,
}

impl Ink {
    pub fn new(theme: &SerpantinumTheme) -> Self {
        let full = std::env::var("COLORTERM").is_ok_and(|v| v.contains("truecolor") || v.contains("24bit"));
        if !full {
            return Self { accent: Color::Blue, on_accent: Color::Black, line: Color::DarkGray, red: Color::Red, green: Color::Green };
        }
        let rgb = |c: Color32| Color::Rgb(c.r(), c.g(), c.b());
        let a = theme.mauve;
        let bright = 0.299 * f32::from(a.r()) + 0.587 * f32::from(a.g()) + 0.114 * f32::from(a.b()) > 140.0;
        Self { accent: rgb(a), on_accent: if bright { Color::Rgb(16, 16, 18) } else { Color::White }, line: rgb(theme.surface2.to_opaque()), red: rgb(theme.red), green: rgb(theme.green) }
    }
}

/// Every key, for the help and for the README.
pub fn keys() -> Vec<(&'static str, &'static str)> {
    vec![
        ("↑ ↓  j k", tr("Move")),
        ("→ Enter l", tr("Open")),
        ("← Backspace h", tr("Parent folder")),
        ("g G  ~", tr("First, last, home folder")),
        ("Space  v  Ctrl+A", tr("Select one, a range, all")),
        ("y  x  p", tr("Copy, cut, paste")),
        ("d", tr("Move to trash")),
        ("D", tr("Delete permanently")),
        ("a", tr("New file, or folder with / at the end")),
        ("r", tr("Rename, or restore from the trash")),
        ("u  Ctrl+R", tr("Undo, redo")),
        ("/  s", tr("Filter this folder, search below it")),
        ("b  f", tr("Go to a place, add a favourite")),
        (".  ,", tr("Hidden files, sorting")),
        ("t  1-9  Ctrl+W", tr("New tab, switch, close")),
        ("e  !", tr("Edit in the terminal, shell here")),
        ("Esc", tr("Clear the selection, filter or search, or stop")),
        ("q", tr("Quit")),
    ]
}

/// Text from a file or its name, safe to print: nothing in it can steer the terminal or turn the
/// line around.
pub fn clean(text: &str) -> String {
    text.chars().map(|c| if c.is_control() || matches!(c, '\u{200e}' | '\u{200f}' | '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}') { '�' } else { c }).collect()
}

fn width(text: &str) -> usize {
    Span::raw(text).width()
}

/// `text` in at most `room` columns, with `…` where it was cut.
fn cut(text: &str, room: usize) -> String {
    if width(text) <= room {
        return text.to_owned();
    }
    let mut out = String::new();
    let mut used = 1;
    for c in text.chars() {
        used += width(c.encode_utf8(&mut [0; 4]));
        if used > room {
            break;
        }
        out.push(c);
    }
    if room > 0 {
        out.push('…');
    }
    out
}

/// The end of `text`, for paths.
fn cut_front(text: &str, room: usize) -> String {
    if width(text) <= room {
        return text.to_owned();
    }
    let back = cut(&text.chars().rev().collect::<String>(), room);
    back.chars().rev().collect()
}

fn path_text(path: &std::path::Path) -> String {
    let text = dirs::home_dir().and_then(|h| path.strip_prefix(h).ok().map(|rest| if rest.as_os_str().is_empty() { "~".to_owned() } else { format!("~/{}", rest.display()) }));
    clean(&text.unwrap_or_else(|| path.display().to_string()))
}

fn icon(item: &FileItem) -> &'static str {
    if item.is_dir { icons::FOLDER } else { file_item::specific_icon(&item.name).map_or(item.file_type.icon(), |(glyph, _)| glyph) }
}

fn item_style(item: &FileItem, ink: &Ink) -> Style {
    let style = match item.file_type {
        _ if item.is_dir => Style::new().fg(ink.accent).add_modifier(Modifier::BOLD),
        FileType::Executable => Style::new().fg(ink.green),
        _ => Style::new(),
    };
    if item.is_hidden { style.add_modifier(Modifier::DIM) } else { style }
}

/// One file: its icon and name, and `end` at the right when there is room for both.
fn file_row(item: &FileItem, room: usize, end: &str, mark: bool, lit: Option<Style>, ink: &Ink) -> Row<'static> {
    let style = lit.unwrap_or_else(|| item_style(item, ink));
    let end = if room >= width(end) + 24 { end } else { "" };
    let name_room = room.saturating_sub(5 + width(end) + usize::from(!end.is_empty()));
    let slash = if item.is_dir { "/" } else { "" };
    let name = cut(&format!("{}{slash}", clean(&item.name)), name_room);
    let gap = room.saturating_sub(5 + width(&name) + width(end));
    let bar = if mark { Span::styled("▌", if lit.is_some() { style } else { Style::new().fg(ink.accent) }) } else { Span::styled(" ", style.remove_modifier(Modifier::all())) };
    Row::from(vec![bar, Span::styled(format!("{}  {name}{}", icon(item), " ".repeat(gap)), style), Span::styled(format!("{end} "), if lit.is_some() { style } else { Style::new().add_modifier(Modifier::DIM) })])
}

/// The first row to show so that `at` is in sight, moving as little as possible.
fn scrolled(top: usize, at: usize, rows: usize, count: usize) -> usize {
    let margin = 2.min(rows.saturating_sub(1) / 2);
    top.min(at.saturating_sub(margin)).max((at + 1 + margin).saturating_sub(rows)).min(count.saturating_sub(rows))
}

/// Draws everything. `pictures` is the size of a letter where pictures can be shown. Returns where
/// one goes.
pub fn draw(frame: &mut Frame, app: &mut App, ink: &Ink, pictures: Option<(f32, f32)>) -> Option<Rect> {
    let area = frame.area();
    app.spots = Spots::default();
    if area.width < 4 || area.height < 3 {
        return None;
    }
    let [head, tabs, body, foot] = Layout::vertical([Constraint::Length(1), Constraint::Length(u16::from(app.tabs.len() > 1)), Constraint::Min(1), Constraint::Length(1)]).areas(area);
    header(frame, app, ink, head);
    if app.tabs.len() > 1 {
        tab_row(frame, app, ink, tabs);
    }
    let [left, middle, right] = match body.width {
        90.. => Layout::horizontal([Constraint::Percentage(20), Constraint::Percentage(44), Constraint::Fill(1)]).areas(body),
        56.. => Layout::horizontal([Constraint::Length(0), Constraint::Percentage(55), Constraint::Fill(1)]).areas(body),
        _ => Layout::horizontal([Constraint::Length(0), Constraint::Fill(1), Constraint::Length(0)]).areas(body),
    };
    above(frame, app, ink, left);
    listing(frame, app, ink, middle);
    let spot = preview(frame, app, ink, right, pictures);
    footer(frame, app, ink, foot);
    question(frame, app, ink, area);
    spot
}

fn header(frame: &mut Frame, app: &App, ink: &Ink, area: Rect) {
    let tab = app.tab();
    let mut end = Vec::new();
    if app.options.show_hidden {
        end.push(tr("Hidden files").to_owned());
    }
    if tab.marks() > 0 {
        end.push(trf("{} selected", &[&tab.marks()]));
    }
    let end = end.join("  ");
    let room = usize::from(area.width).saturating_sub(width(&end) + 3);
    let mut row = vec![Span::raw(" "), Span::styled(cut_front(&path_text(&tab.path), room), Style::new().fg(ink.accent).add_modifier(Modifier::BOLD))];
    let about = match &tab.query {
        Some(query) => format!("  {}", trf("results for “{}”", &[&clean(query)])),
        None if !tab.filter.is_empty() => format!("  /{}", clean(&tab.filter)),
        None => String::new(),
    };
    row.push(Span::raw(cut(&about, room.saturating_sub(width(&row[1].content)))));
    frame.render_widget(Row::from(row), area);
    frame.render_widget(Row::styled(format!("{end} "), Style::new().fg(ink.accent)).right_aligned(), area);
}

fn tab_row(frame: &mut Frame, app: &mut App, ink: &Ink, area: Rect) {
    let room = (area.width / app.tabs.len() as u16).clamp(5, 24);
    // As many as fit, with the one in use among them
    let fit = usize::from(area.width / room).max(1);
    let first = (app.active + 1).saturating_sub(fit);
    for (at, idx) in (first..app.tabs.len()).take(fit).enumerate() {
        let spot = Rect { x: area.x + at as u16 * room, width: room, ..area };
        let path = &app.tabs[idx].path;
        let name = clean(&path.file_name().unwrap_or(path.as_os_str()).to_string_lossy());
        let style = if idx == app.active { Style::new().fg(ink.on_accent).bg(ink.accent) } else { Style::new().add_modifier(Modifier::DIM) };
        let text = cut(&format!(" {} {name}", idx + 1), usize::from(room) - 1);
        frame.render_widget(Row::styled(format!("{text}{}", " ".repeat((usize::from(room) - 1).saturating_sub(width(&text)))), style), Rect { width: room - 1, ..spot });
        app.spots.tabs.push((spot, idx));
    }
}

fn above(frame: &mut Frame, app: &mut App, ink: &Ink, area: Rect) {
    if area.width < 4 {
        return;
    }
    let inner = Rect { width: area.width - 1, ..area };
    let at = app.above.iter().position(|i| i.path == app.tab().path);
    let top = at.map_or(0, |at| scrolled(0, at, usize::from(area.height), app.above.len()));
    let rows = app.above.iter().enumerate().skip(top).take(usize::from(area.height));
    let rows: Vec<Row> = rows.map(|(i, item)| file_row(item, usize::from(inner.width), "", false, (Some(i) == at).then(|| Style::new().bg(ink.line)), ink)).collect();
    frame.render_widget(Paragraph::new(rows), inner);
    rule(frame, ink, area);
    (app.spots.parent, app.spots.parent_top) = (inner, top);
}

/// A thin line at the right edge of a column.
fn rule(frame: &mut Frame, ink: &Ink, area: Rect) {
    let rows: Vec<Row> = (0..area.height).map(|_| Row::styled("│", Style::new().fg(ink.line))).collect();
    frame.render_widget(Paragraph::new(rows), Rect { x: area.right() - 1, width: 1, ..area });
}

fn listing(frame: &mut Frame, app: &mut App, ink: &Ink, area: Rect) {
    let split = area.right() < frame.area().right();
    let inner = Rect { width: area.width - u16::from(split), ..area };
    if split {
        rule(frame, ink, area);
    }
    let rows = usize::from(inner.height);
    let sort = app.options.sort_by;
    let searching = app.searching();
    let tab = app.tab_mut();
    tab.top = scrolled(tab.top, tab.cursor, rows, tab.len());
    if tab.len() == 0 {
        let text = match &tab.error {
            Some(err) => clean(err),
            None if searching => tr("Searching…").to_owned(),
            None if tab.query.is_some() || !tab.filter.is_empty() => tr("Nothing found").to_owned(),
            None => tr("This folder is empty").to_owned(),
        };
        let style = if tab.error.is_some() { Style::new().fg(ink.red) } else { Style::new().add_modifier(Modifier::DIM) };
        frame.render_widget(Paragraph::new(text).style(style).wrap(ratatui::widgets::Wrap { trim: true }), inner.inner(ratatui::layout::Margin::new(1.min(inner.width / 2), 0)));
    }
    let list: Vec<Row> = (tab.top..tab.len())
        .take(rows)
        .filter_map(|at| Some((at, tab.row(at)?)))
        .map(|(at, item)| {
            let end = match sort {
                _ if tab.query.is_some() => item.path.parent().and_then(|p| p.strip_prefix(&tab.path).ok()).map(|p| cut_front(&clean(&p.to_string_lossy()), 24)).unwrap_or_default(),
                SortBy::Modified => item.formatted_date(),
                _ if item.is_dir => String::new(),
                _ => item.formatted_size(),
            };
            let lit = (at == tab.cursor).then(|| Style::new().fg(ink.on_accent).bg(ink.accent));
            file_row(item, usize::from(inner.width), &end, tab.is_marked(at), lit, ink)
        })
        .collect();
    frame.render_widget(Paragraph::new(list), inner);
    app.spots.list = inner;
}

fn preview(frame: &mut Frame, app: &App, ink: &Ink, area: Rect, pictures: Option<(f32, f32)>) -> Option<Rect> {
    if area.width < 10 {
        return None;
    }
    let area = Rect { x: area.x + 1, width: area.width - 2, ..area };
    let item = app.tab().here()?;
    let shown = app.previews.of(&item.path);
    let room = usize::from(area.width);
    let mut facts = vec![Row::from(cut(&clean(&item.name), room)).style(Style::new().add_modifier(Modifier::BOLD))];
    for (name, value) in shown.iter().flat_map(|p| &p.facts).filter(|(name, _)| *name != tr("Location")) {
        let value = cut(&clean(value), room.saturating_sub(width(name) + 2));
        facts.push(Row::from(vec![Span::styled(format!("{name}  "), Style::new().add_modifier(Modifier::DIM)), Span::raw(value)]));
    }
    facts.truncate(8);
    let below = facts.len() as u16;
    let Some(what) = shown.map(|p| &p.what) else {
        frame.render_widget(Paragraph::new(facts), area);
        return None;
    };
    let text_rows = |rows: Vec<Row<'static>>, frame: &mut Frame| frame.render_widget(Paragraph::new(rows), area);
    match what {
        What::Folder(items) if items.is_empty() => text_rows(vec![Row::from(tr("This folder is empty")).style(Style::new().add_modifier(Modifier::DIM))], frame),
        What::Folder(items) => text_rows(items.iter().take(usize::from(area.height)).map(|i| file_row(i, room, "", false, None, ink)).collect(), frame),
        What::Text(text) => text_rows(text.lines().take(usize::from(area.height)).map(|l| Row::from(cut(&clean(&l.replace('\t', "    ")), room))).collect(), frame),
        What::Picture(p) if pictures.is_some() && area.height > below + 4 => {
            let most = Rect { height: area.height - below - 1, ..area };
            let spot = Rect { height: super::picture::rows(p.size, most, pictures.unwrap_or_default()), ..most };
            let words = Rect { y: spot.bottom() + 1, height: below, ..area };
            frame.render_widget(Paragraph::new(facts), words);
            return Some(spot);
        }
        What::Picture(_) | What::Nothing => frame.render_widget(Paragraph::new(facts), area),
    }
    None
}

fn footer(frame: &mut Frame, app: &App, ink: &Ink, area: Rect) {
    let dim = Style::new().add_modifier(Modifier::DIM);
    let end = app.free.map(|free| format!("{} ", trf("{} free", &[&file_item::format_bytes(free)]))).unwrap_or_default();
    let room = usize::from(area.width).saturating_sub(width(&end) + 2);
    if let Some(Ask::Line { kind, text, at, error }) = &app.ask {
        let label = match kind {
            Line::New => tr("New (end with / for a folder): "),
            Line::Rename(_) => tr("Rename: "),
            Line::Filter => "/",
            Line::Search => tr("Search: "),
        };
        let error = error.as_ref().map(|e| format!("  {}", clean(e))).unwrap_or_default();
        let room = usize::from(area.width).saturating_sub(width(label) + width(&error) + 2);
        // Long names scroll so the place being typed at stays in sight
        let before = cut_front(&clean(&text.chars().take(*at).collect::<String>()), room);
        let after = cut(&clean(&text.chars().skip(*at).collect::<String>()), room.saturating_sub(width(&before)));
        let x = area.x + (1 + width(label) + width(&before)) as u16;
        frame.render_widget(Row::from(vec![Span::raw(" "), Span::styled(label, Style::new().fg(ink.accent)), Span::raw(before), Span::raw(after), Span::styled(error, Style::new().fg(ink.red))]), area);
        frame.set_cursor_position(Position::new(x.min(area.right().saturating_sub(1)), area.y));
        return;
    }
    let job = app.engine.jobs.iter().find(|j| matches!(j.state, crate::fs::engine::JobState::Running | crate::fs::engine::JobState::Waiting));
    let row = if let Some(job) = job {
        const BAR: usize = 20;
        let done = job.shared.fraction().unwrap_or(0.0).clamp(0.0, 1.0);
        let title = cut(&clean(&job.title), room.saturating_sub(BAR + 7));
        let full = (done * BAR as f32).round() as usize;
        Row::from(vec![Span::raw(format!(" {title} ")), Span::styled("━".repeat(full), Style::new().fg(ink.accent)), Span::styled("━".repeat(BAR - full), Style::new().fg(ink.line)), Span::raw(format!(" {:.0}%", done * 100.0))])
    } else if let Some(message) = app.message() {
        Row::from(format!(" {}", cut(&clean(message), room)))
    } else {
        let tab = app.tab();
        let place = if tab.len() == 0 { String::new() } else { format!("{}/{}", tab.cursor + 1, tab.len()) };
        Row::from(format!(" {place}  {}", cut(tr("? for all keys"), room.saturating_sub(place.len() + 2)))).style(dim)
    };
    frame.render_widget(row, area);
    if usize::from(area.width) > width(&end) + 40 {
        frame.render_widget(Row::styled(end, dim).right_aligned(), area);
    }
}

/// A box in the middle, as big as its rows need. Returns the room inside.
fn popup(frame: &mut Frame, ink: &Ink, area: Rect, title: &str, wide: usize, tall: usize) -> Rect {
    let (w, h) = ((wide as u16 + 4).min(area.width), (tall as u16 + 2).min(area.height));
    let rect = Rect::new(area.x + (area.width - w) / 2, area.y + (area.height - h) / 2, w, h);
    frame.render_widget(Clear, rect);
    let block = Block::bordered().border_type(BorderType::Rounded).border_style(Style::new().fg(ink.accent)).title(format!(" {} ", cut(title, usize::from(w.saturating_sub(4)))));
    let inner = block.inner(rect);
    frame.render_widget(block, rect);
    inner.inner(ratatui::layout::Margin::new(1.min(inner.width / 2), 0))
}

fn choices(list: &[(&str, &str)], ink: &Ink) -> Vec<Row<'static>> {
    list.iter().map(|(key, what)| Row::from(vec![Span::styled((*key).to_owned(), Style::new().fg(ink.accent).add_modifier(Modifier::BOLD)), Span::raw(format!("  {what}"))])).collect()
}

fn question(frame: &mut Frame, app: &App, ink: &Ink, area: Rect) {
    let mut boxed = |title: &str, rows: Vec<Row<'static>>| {
        let wide = rows.iter().map(Row::width).max().unwrap_or(0).max(width(title) + 2);
        let room = popup(frame, ink, area, title, wide, rows.len());
        frame.render_widget(Paragraph::new(rows), room);
    };
    let room = usize::from(area.width).saturating_sub(4);
    match &app.ask {
        None | Some(Ask::Line { .. }) => {}
        Some(Ask::Sure { question, .. }) => {
            let words = clean(question);
            // Long names wrap instead of hiding what is being asked
            let mut rows = wrap(&words, room.min(64)).into_iter().map(Row::from).collect::<Vec<_>>();
            rows.push(Row::default());
            rows.extend(choices(&[("y", tr("Yes")), ("n", tr("No"))], ink));
            boxed("Eclipse", rows);
        }
        Some(Ask::Conflict(request)) => {
            let name = clean(&request.target.file_name().unwrap_or_default().to_string_lossy());
            let about = |info: &crate::fs::engine::EntryInfo| {
                let when = file_item::format_date(info.modified);
                if info.is_dir { format!("{}  {when}", tr("Folder")) } else { format!("{}  {when}", file_item::format_bytes(info.size)) }
            };
            let mut rows: Vec<Row> = wrap(&trf("“{}” already exists", &[&name]), room.min(64)).into_iter().map(Row::from).collect();
            for (label, info) in [(tr("There now"), &request.target_info), (tr("New one"), &request.source_info)] {
                rows.push(Row::from(vec![Span::styled(format!("{label}  "), Style::new().add_modifier(Modifier::DIM)), Span::raw(about(info))]));
            }
            rows.push(Row::default());
            let mut list = vec![("r", tr("Replace, the old one goes to the trash")), ("k", tr("Keep both")), ("s", tr("Skip"))];
            if request.can_merge() {
                list.push(("m", tr("Merge")));
            }
            list.push(("Esc", tr("Cancel")));
            rows.extend(choices(&list, ink));
            rows.push(Row::from(tr("With Shift: the same for all that follow")).style(Style::new().add_modifier(Modifier::DIM)));
            boxed("Eclipse", rows);
        }
        Some(Ask::Sort) => {
            let now = |by: SortBy, name: &'static str| if app.options.sort_by == by { format!("{name}  {}", if app.options.sort_order == SortOrder::Ascending { "↑" } else { "↓" }) } else { name.to_owned() };
            let names = [now(SortBy::Name, tr("Name")), now(SortBy::Size, tr("Size")), now(SortBy::Modified, tr("Modified")), now(SortBy::Type, tr("Type"))];
            boxed(tr("Sort by"), choices(&[("n", &names[0]), ("s", &names[1]), ("m", &names[2]), ("t", &names[3]), ("r", tr("Other way round"))], ink));
        }
        Some(Ask::Places { list, at }) => {
            let rows = list.len().min(usize::from(area.height).saturating_sub(2));
            let wide = list.iter().map(|(name, path, _)| width(&clean(name)) + width(&path_text(path)) + 7).max().unwrap_or(0).min(room);
            let top = scrolled(0, *at, rows, list.len());
            let inner = popup(frame, ink, area, tr("Go to"), wide, rows);
            let room = usize::from(inner.width);
            let rows: Vec<Row> = list
                .iter()
                .enumerate()
                .skip(top)
                .take(rows)
                .map(|(i, (name, path, glyph))| {
                    let name = cut(&clean(name), room.saturating_sub(4));
                    let path = cut_front(&path_text(path), room.saturating_sub(width(&name) + 6));
                    let gap = room.saturating_sub(width(&name) + width(&path) + 3);
                    let (style, dim) = if i == *at { (Style::new().fg(ink.on_accent).bg(ink.accent), Style::new().fg(ink.on_accent).bg(ink.accent)) } else { (Style::new(), Style::new().add_modifier(Modifier::DIM)) };
                    Row::from(vec![Span::styled(format!("{glyph}  {name}{}", " ".repeat(gap)), style), Span::styled(path, dim)])
                })
                .collect();
            frame.render_widget(Paragraph::new(rows), inner);
        }
        Some(Ask::Keys { top }) => {
            let list = keys();
            let wide = list.iter().map(|(k, _)| width(k)).max().unwrap_or(0);
            let rows: Vec<Row> = list.iter().map(|(key, what)| Row::from(vec![Span::styled(format!("{key}{}  ", " ".repeat(wide - width(key))), Style::new().fg(ink.accent)), Span::raw((*what).to_owned())])).collect();
            let hidden = rows.len().saturating_sub(usize::from(area.height).saturating_sub(2));
            boxed(tr("All keys"), rows.into_iter().skip((*top).min(hidden)).collect());
        }
    }
}

fn wrap(text: &str, room: usize) -> Vec<String> {
    let (mut rows, mut row) = (Vec::new(), String::new());
    for word in text.split(' ') {
        let mut word = word.to_owned();
        if !row.is_empty() && width(&row) + 1 + width(&word) > room {
            rows.push(std::mem::take(&mut row));
        }
        while width(&word) > room.max(1) {
            let mut head = String::new();
            while let Some(c) = word.chars().next().filter(|c| width(&head) + width(c.encode_utf8(&mut [0; 4])) <= room.max(2)) {
                head.push(c);
                word.remove(0);
            }
            rows.push(head);
        }
        if !row.is_empty() {
            row.push(' ');
        }
        row.push_str(&word);
    }
    rows.push(row);
    rows
}
