//! Eclipse in a terminal: `eclipse -t [folder]`. The same files, trash, undo and favourites as the window,
//! drawn with text. `state` decides, `view` draws, and this file talks to the terminal.
mod picture;
mod preview;
mod state;
mod view;

use std::io::{self, IsTerminal, Write};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant};

use ratatui::Terminal;
use ratatui::backend::CrosstermBackend;
use ratatui::crossterm::event::{self, DisableBracketedPaste, DisableMouseCapture, EnableBracketedPaste, EnableMouseCapture, Event, KeyEventKind};
use ratatui::crossterm::terminal::{self, EnterAlternateScreen, LeaveAlternateScreen};
use ratatui::crossterm::{cursor, execute};

use crate::i18n::{tr, trf};
use crate::settings::Settings;
use crate::ui::theme::SerpantinumTheme;
use state::{App, Want};

type Screen = Terminal<CrosstermBackend<io::Stdout>>;

struct Args {
    folder: Option<PathBuf>,
    cwd_file: Option<PathBuf>,
}

fn parse(args: &[String]) -> Result<Args, String> {
    let mut out = Args { folder: None, cwd_file: None };
    let mut args = args.iter();
    while let Some(arg) = args.next() {
        if let Some(file) = arg.strip_prefix("--cwd-file=") {
            out.cwd_file = Some(file.into());
        } else if arg == "--cwd-file" {
            out.cwd_file = Some(args.next().ok_or("--cwd-file needs a file")?.into());
        } else if arg.starts_with('-') && !Path::new(arg).exists() || out.folder.is_some() {
            return Err(format!("unknown argument: {arg}\nusage: eclipse -t [folder] [--cwd-file FILE]"));
        } else {
            out.folder = Some(arg.into());
        }
    }
    Ok(out)
}

fn take_screen() -> io::Result<()> {
    terminal::enable_raw_mode()?;
    execute!(io::stdout(), EnterAlternateScreen, EnableMouseCapture, EnableBracketedPaste)
}

fn give_back() {
    let _ = execute!(io::stdout(), DisableBracketedPaste, DisableMouseCapture, LeaveAlternateScreen, cursor::Show);
    let _ = terminal::disable_raw_mode();
}

pub fn run(args: &[String]) -> Result<(), String> {
    let args = parse(args)?;
    if !io::stdout().is_terminal() || !io::stdin().is_terminal() {
        return Err("eclipse -t has to be started in a terminal".to_owned());
    }
    let settings = Settings::load();
    crate::i18n::set_language(crate::i18n::resolve(&settings.language));
    let cwd = std::env::current_dir().unwrap_or_else(|_| dirs::home_dir().unwrap_or_else(|| "/".into()));
    let start = args.folder.map_or(cwd.clone(), |f| cwd.join(f));
    let start = start.canonicalize().map_err(|err| format!("{}: {err}", start.display()))?;
    // A file: its folder. One day it could be selected too, but a folder is what was asked for
    let start = if start.is_dir() { start } else { start.parent().map(Path::to_path_buf).unwrap_or(start) };

    // A crash gives the terminal back before it says why. Threads that only read a preview may fail quietly
    let main = std::thread::current().id();
    let before = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |info| {
        if std::thread::current().id() == main {
            give_back();
            before(info);
        }
    }));

    let mut app = App::new(start, settings, true);
    let result = take_screen().and_then(|()| blank()).and_then(|mut screen| follow(&mut screen, &mut app));
    // Half-made copies are cleaned up before leaving
    let since = Instant::now();
    app.stop_jobs();
    while app.engine.running() && since.elapsed() < Duration::from_secs(5) {
        app.engine.poll();
        std::thread::sleep(Duration::from_millis(20));
    }
    give_back();
    if let Some(file) = args.cwd_file {
        use std::os::unix::ffi::OsStrExt;
        std::fs::write(&file, app.tab().path.as_os_str().as_bytes()).map_err(|err| format!("{}: {err}", file.display()))?;
    }
    result.map_err(|err| err.to_string())
}

/// An empty screen to draw on. `Terminal::clear` would first ask the terminal where its cursor is and
/// give up when no answer comes.
fn blank() -> io::Result<Screen> {
    execute!(io::stdout(), terminal::Clear(terminal::ClearType::All))?;
    Terminal::new(CrosstermBackend::new(io::stdout()))
}

/// The width and height of one letter, in pixels.
fn cell() -> (f32, f32) {
    match terminal::window_size() {
        Ok(s) if s.width > 0 && s.height > 0 && s.columns > 0 && s.rows > 0 => (f32::from(s.width) / f32::from(s.columns), f32::from(s.height) / f32::from(s.rows)),
        _ => (10.0, 20.0),
    }
}

fn follow(screen: &mut Screen, app: &mut App) -> io::Result<()> {
    let mut colours = crate::theme_watch::ThemeWatch::new(&app.ctx);
    let mut ink = view::Ink::new(&SerpantinumTheme::from_settings(&app.settings));
    let pictures = picture::supported();
    let mut picture = picture::Screen::default();
    let mut stale = true;
    while !app.done {
        if colours.as_mut().is_some_and(|c| c.changed(&app.ctx)) {
            ink = view::Ink::new(&SerpantinumTheme::from_settings(&app.settings));
            stale = true;
        }
        stale |= app.tick();
        if stale {
            let size = cell();
            let mut spot = None;
            screen.draw(|frame| spot = view::draw(frame, app, &ink, pictures.then_some(size)))?;
            // A question on top hides the picture, which would otherwise shine through
            let want = spot.filter(|_| app.ask.is_none()).and_then(|area| {
                let path = &app.tab().here()?.path;
                match &app.previews.of(path)?.what {
                    preview::What::Picture(p) => Some((path.as_path(), p, area)),
                    _ => None,
                }
            });
            if pictures {
                picture.sync(&mut io::stdout(), want, size)?;
            }
            stale = false;
        }
        let mut wait = Duration::from_millis(if app.busy() { 40 } else { 200 });
        while event::poll(wait)? {
            wait = Duration::ZERO;
            stale = true;
            match event::read()? {
                Event::Key(key) if key.kind != KeyEventKind::Release => app.key(key),
                Event::Mouse(mouse) => app.mouse(mouse),
                Event::Paste(text) => app.pasted(&text),
                Event::Resize(..) => {
                    picture.sync(&mut io::stdout(), None, cell())?;
                    *screen = blank()?;
                }
                _ => {}
            }
            if app.done || app.want.is_some() {
                break;
            }
        }
        if let Some(want) = app.want.take() {
            picture.sync(&mut io::stdout(), None, cell())?;
            give_back();
            if let Err(err) = outside(want) {
                app.say(err);
            }
            take_screen()?;
            picture.forget();
            *screen = blank()?;
            app.read();
            stale = true;
        }
    }
    picture.sync(&mut io::stdout(), None, cell())
}

/// Hand the terminal to a shell or an editor until it is closed.
fn outside(want: Want) -> Result<(), String> {
    let var = |name: &str| std::env::var(name).ok().filter(|v| !v.trim().is_empty());
    let mut command = match &want {
        Want::Shell(folder) => {
            let mut command = Command::new(var("SHELL").unwrap_or_else(|| "/bin/sh".to_owned()));
            println!("{}", tr("Type exit to go back to Eclipse"));
            command.current_dir(folder);
            command
        }
        Want::Edit(file) => {
            let editor = var("VISUAL").or_else(|| var("EDITOR")).ok_or_else(|| tr("Set $EDITOR to edit files here").to_owned())?;
            let mut words = editor.split_whitespace();
            let mut command = Command::new(words.next().unwrap_or_default());
            command.args(words).arg(file);
            if let Some(folder) = file.parent() {
                command.current_dir(folder);
            }
            command
        }
    };
    let _ = io::stdout().flush();
    command.status().map(drop).map_err(|err| trf("Could not start {}: {}", &[&command.get_program().to_string_lossy(), &err]))
}

#[cfg(test)]
mod tests;
