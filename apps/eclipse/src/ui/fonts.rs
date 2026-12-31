//! Interface font installation and discovery of the fonts installed on the system.
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Arc;

use eframe::egui;

use super::icons;

/// Install the interface font (the bundled Adwaita Sans unless `custom` points at a font file).
/// Adwaita Sans stays behind a custom font as a fallback for glyphs it lacks.
pub fn install(ctx: &egui::Context, custom: Option<&Path>) {
    let mut fonts = egui::FontDefinitions::default();

    fonts.font_data.insert(
        "adwaita_sans".to_owned(),
        Arc::new(egui::FontData::from_static(include_bytes!("../../assets/fonts/AdwaitaSans-Regular.ttf"))),
    );
    let proportional = fonts.families.entry(egui::FontFamily::Proportional).or_default();
    proportional.insert(0, "adwaita_sans".to_owned());

    if let Some(data) = custom.and_then(|p| std::fs::read(p).ok()) {
        fonts.font_data.insert("custom_ui".to_owned(), Arc::new(egui::FontData::from_owned(data)));
        fonts.families.entry(egui::FontFamily::Proportional).or_default().insert(0, "custom_ui".to_owned());
    }

    // Headings: the same letters, bold where the font can be (Adwaita Sans can)
    let mut row = fonts.families.get(&egui::FontFamily::Proportional).cloned().unwrap_or_default();
    for name in row.iter_mut().filter(|n| *n == "adwaita_sans" || *n == "custom_ui") {
        let mut data = (*fonts.font_data[name]).clone();
        data.tweak.coords = egui::epaint::text::VariationCoords::new([(b"wght", 700.0)]);
        *name = format!("{name}_bold");
        fonts.font_data.insert(name.clone(), Arc::new(data));
    }
    fonts.families.insert(egui::FontFamily::Name(BOLD.into()), row);

    // Icons: the Symbols Nerd Font Mono Serpantinum pins, in a family of its own with no
    // fallback, so every icon comes from one font with identical metrics.
    fonts.font_data.insert(
        "nerd_symbols".to_owned(),
        Arc::new(egui::FontData::from_static(icons::FONT_DATA)),
    );
    fonts.families.insert(egui::FontFamily::Name(icons::FAMILY.into()), vec!["nerd_symbols".to_owned()]);

    // Letters all of one width for the terminal, with the icon font behind them for what prompts draw
    let mut row = Vec::new();
    if let Some(data) = TERMINAL_FONT.get().cloned().flatten() {
        fonts.font_data.insert("terminal".to_owned(), data);
        row.push("terminal".to_owned());
    }
    row.extend(fonts.families.get(&egui::FontFamily::Monospace).cloned().unwrap_or_default());
    row.extend(["nerd_symbols".to_owned(), "adwaita_sans".to_owned()]);
    fonts.families.insert(egui::FontFamily::Name(TERMINAL.into()), row);

    ctx.set_fonts(fonts);
}

/// The font family of headings.
pub const BOLD: &str = "bold";
/// The font family of the terminal panel.
pub const TERMINAL: &str = "terminal";
static TERMINAL_FONT: std::sync::OnceLock<Option<Arc<egui::FontData>>> = std::sync::OnceLock::new();

/// Load the font of the user's own terminal, once a terminal is first opened: the one Ghostty is
/// set to, else the system's monospace one.
pub fn load_terminal(ctx: &egui::Context, custom: Option<&Path>) {
    if TERMINAL_FONT.get().is_some() {
        return;
    }
    let config = crate::home::config_dir().and_then(|c| std::fs::read_to_string(c.join("ghostty/config")).ok()).unwrap_or_default();
    let setting = |name: &str| {
        config.lines().filter_map(|l| l.split_once('=')).find(|(key, _)| key.trim() == name).map(|(_, value)| value.trim().trim_matches('"').to_owned()).filter(|v| !v.is_empty())
    };
    let family = setting("font-family").unwrap_or_else(|| "monospace".to_owned());
    let style = setting("font-style").map(|s| format!(":style={s}")).unwrap_or_default();
    let found = Command::new("fc-match").args(["--format", "%{file}", &format!("{family}{style}:spacing=mono")]).stderr(Stdio::null()).output().ok();
    let data = found.and_then(|o| std::fs::read(String::from_utf8_lossy(&o.stdout).trim()).ok()).filter(|data| ab_glyph::FontRef::try_from_slice(data).is_ok());
    let _ = TERMINAL_FONT.set(data.map(|data| Arc::new(egui::FontData::from_owned(data))));
    install(ctx, custom);
}

/// One installed font family and the file of its regular style.
#[derive(Debug, Clone)]
pub struct SystemFont {
    pub family: String,
    pub path: PathBuf,
}

/// Installed font families (via fontconfig), regular style only, sorted by name.
pub fn system_fonts() -> &'static [SystemFont] {
    static CACHED: std::sync::OnceLock<Vec<SystemFont>> = std::sync::OnceLock::new();
    CACHED.get_or_init(|| {
        let Some(output) = Command::new("fc-list")
            .args(["--format", "%{file}\t%{family[0]}\t%{style[0]}\n"])
            .stderr(Stdio::null())
            .output()
            .ok()
            .filter(|o| o.status.success())
        else {
            return Vec::new();
        };
        let text = String::from_utf8_lossy(&output.stdout);

        let mut best: std::collections::HashMap<String, (u8, PathBuf)> = std::collections::HashMap::new();
        for line in text.lines() {
            let mut parts = line.split('\t');
            let (Some(file), Some(family), style) = (parts.next(), parts.next(), parts.next().unwrap_or("")) else { continue };
            let ext = Path::new(file).extension().map(|e| e.to_string_lossy().to_lowercase());
            if !matches!(ext.as_deref(), Some("ttf" | "otf")) || family.is_empty() {
                continue;
            }
            let style = style.to_lowercase();
            let score = match style.as_str() {
                "regular" | "book" | "roman" | "normal" => 0,
                "" => 1,
                s if s.contains("bold") || s.contains("italic") || s.contains("oblique") => 3,
                _ => 2,
            };
            let entry = best.entry(family.to_owned()).or_insert((u8::MAX, PathBuf::new()));
            if score < entry.0 {
                *entry = (score, PathBuf::from(file));
            }
        }
        let mut list: Vec<SystemFont> = best
            .into_iter()
            .filter(|(_, (score, _))| *score < 3)
            .map(|(family, (_, path))| SystemFont { family, path })
            .collect();
        list.sort_by_key(|f| f.family.to_lowercase());
        list
    }).as_slice()
}

/// Pre-scan installed fonts on a background thread so opening Appearance settings never stalls.
pub fn preload() {
    std::thread::spawn(|| {
        let _ = system_fonts();
    });
}
