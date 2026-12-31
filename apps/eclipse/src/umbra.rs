//! The user's Umbra shell, read and never written: how its glass looks, its corners and motion,
//! and what its Settings say about the file manager.
use std::path::{Path, PathBuf};

use eframe::egui::Color32;

use crate::settings::{Glass, Settings, StartLocation};

#[derive(Debug, Clone, PartialEq)]
pub struct Umbra {
    pub glass: Glass,
    /// The colour of its glass and how much of it covers the wallpaper, 0 to 1.
    shade: Option<(Color32, f32)>,
    corners: f32,
    motion: bool,
    last_folder: bool,
    one_click: bool,
}

/// What the window is made of.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Look {
    pub opacity: u8,
    /// The colour of the surfaces, instead of the palette's own.
    pub shade: Option<Color32>,
    pub blur: bool,
}

/// Where Umbra keeps its settings, and where it tells other programs about its glass.
pub fn folders() -> Vec<PathBuf> {
    [crate::home::config_dir().map(|c| c.join("umbra-shell")), crate::home::home_dir().map(|h| h.join(".local/state/umbra"))].into_iter().flatten().collect()
}

/// The pictures Umbra can put on the desktop.
pub fn is_wallpaper(path: &Path) -> bool {
    let kind = path.extension().and_then(|e| e.to_str()).map(str::to_ascii_lowercase);
    matches!(kind.as_deref(), Some("png" | "jpg" | "jpeg" | "webp" | "gif" | "bmp"))
}

/// Asks Umbra to use `picture` as the wallpaper, and waits for its answer.
pub fn set_wallpaper(picture: &Path) -> Result<(), String> {
    let script = crate::home::config_dir().ok_or("no config folder")?.join("scripts/umbra");
    let answer = std::process::Command::new(script).args(["ipc", "wallpaper", "set"]).arg(picture).stdin(std::process::Stdio::null()).output().map_err(|e| e.to_string())?;
    if answer.status.success() {
        return Ok(());
    }
    let said = String::from_utf8_lossy(&answer.stderr);
    Err(said.lines().next().filter(|l| !l.is_empty()).unwrap_or("Umbra did not answer").to_owned())
}

/// Reads Umbra's files again. A file caught half written changes nothing; one that is gone means
/// there is no Umbra.
pub fn refresh(known: &mut Option<Umbra>) {
    if let [config, state] = folders().as_slice() {
        refresh_from(known, &config.join("config.json"), &state.join("glass.json"));
    }
}

fn refresh_from(known: &mut Option<Umbra>, config: &Path, glass: &Path) {
    let Ok(text) = std::fs::read_to_string(config) else {
        *known = None;
        return;
    };
    let Ok(config) = serde_json::from_str::<serde_json::Value>(&text) else { return };
    let shade = std::fs::read_to_string(glass).ok().and_then(|text| parse_shade(&text)).or(known.as_ref().and_then(|u| u.shade));
    *known = Some(Umbra::parse(&config, shade));
}

fn parse_shade(text: &str) -> Option<(Color32, f32)> {
    let json: serde_json::Value = serde_json::from_str(text).ok()?;
    let color = json["shade"].as_str()?;
    // QML writes a colour with some transparency as #aarrggbb
    let color = if color.len() == 9 && color.is_ascii() { format!("#{}", &color[3..]) } else { color.to_owned() };
    Some((crate::ui::theme::parse_hex(&color)?, json["tint"].as_f64()? as f32)).filter(|(_, tint)| (0.0..=1.0).contains(tint))
}

impl Umbra {
    fn parse(config: &serde_json::Value, shade: Option<(Color32, f32)>) -> Self {
        let bars = &config["bars"];
        let glass = match bars["glass"]["style"].as_str() {
            Some("clear") => Glass::Clear,
            Some("dark") => Glass::Dark,
            // Frosted with the blur switched off is only see-through
            _ if bars["glass"]["blur"].as_bool() == Some(false) => Glass::Clear,
            _ => Glass::Frosted,
        };
        Self {
            glass,
            shade,
            corners: (bars["shape"]["corners"].as_f64().unwrap_or(100.0) as f32 / 100.0).clamp(0.0, 2.0),
            motion: bars["motion"].as_str() != Some("off"),
            last_folder: config["files"]["start"].as_str() == Some("last"),
            one_click: config["files"]["oneClick"].as_bool().unwrap_or(false),
        }
    }
}

/// The settings as they apply: with Umbra's in place of Eclipse's own where the user wants that.
pub struct Wishes<'a> {
    settings: &'a Settings,
    umbra: Option<&'a Umbra>,
}

impl<'a> Wishes<'a> {
    pub fn new(settings: &'a Settings, umbra: Option<&'a Umbra>) -> Self {
        Self { settings, umbra }
    }

    fn followed(&self) -> Option<&Umbra> {
        self.umbra.filter(|_| self.settings.follow_umbra)
    }

    pub fn follows(&self) -> bool {
        self.followed().is_some()
    }

    pub fn corners(&self) -> f32 {
        self.followed().map_or(self.settings.corner_scale, |u| u.corners)
    }

    pub fn animations(&self) -> bool {
        self.followed().map_or(self.settings.animations, |u| u.motion)
    }

    pub fn one_click(&self) -> bool {
        self.followed().map_or(self.settings.single_click_open, |u| u.one_click)
    }

    pub fn start(&self) -> StartLocation {
        self.followed().map_or(self.settings.start_location, |u| if u.last_folder { StartLocation::LastVisited } else { StartLocation::Home })
    }

    pub fn glass(&self) -> Glass {
        match self.settings.glass {
            Glass::Umbra => self.umbra.map_or(Glass::Clear, |u| u.glass),
            own => own,
        }
    }

    /// `can_blur` is whether the compositor blurs behind the window when asked to.
    pub fn look(&self, can_blur: bool) -> Look {
        let shade = self.umbra.and_then(|u| u.shade);
        // A colour picked in Eclipse goes before Umbra's
        let color = shade.map(|(color, _)| color).filter(|_| self.settings.theme == "system");
        match self.glass() {
            Glass::Dark => Look { opacity: 100, shade: color, blur: false },
            Glass::Frosted => {
                // Umbra's own tint says nothing about frosted glass while it is set to another look
                let tint = shade.filter(|_| self.umbra.is_some_and(|u| u.glass == Glass::Frosted)).map_or(60, |(_, tint)| (tint * 100.0).round() as u8);
                Look { opacity: if can_blur { tint.clamp(35, 95) } else { tint.clamp(78, 95) }, shade: color, blur: can_blur }
            }
            Glass::Clear | Glass::Umbra => Look { opacity: self.settings.opacity, shade: None, blur: false },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn umbra(config: &str, glass: &str) -> Umbra {
        Umbra::parse(&serde_json::from_str(config).unwrap(), parse_shade(glass))
    }

    #[test]
    fn each_look_of_umbra_is_followed() {
        let settings = Settings::default();
        let look = |style: &str, tint: &str| {
            let u = umbra(&format!(r#"{{"bars":{{"glass":{{"style":"{style}"}}}}}}"#), &format!(r##"{{"shade":"#332314","tint":{tint}}}"##));
            Wishes::new(&settings, Some(&u)).look(true)
        };
        let brown = Some(Color32::from_rgb(0x33, 0x23, 0x14));
        assert_eq!(look("frosted", "0.554"), Look { opacity: 55, shade: brown, blur: true });
        assert_eq!(look("dark", "1"), Look { opacity: 100, shade: brown, blur: false });
        assert_eq!(look("clear", "0.5"), Look { opacity: settings.opacity, shade: None, blur: false });
        // Without blur behind it, frosted glass has to cover more
        let u = umbra("{}", r##"{"shade":"#ff332314","tint":0.5}"##);
        let look = Wishes::new(&settings, Some(&u)).look(false);
        assert!(look.opacity >= 78 && !look.blur && look.shade == brown);
        let own = Settings { glass: Glass::Dark, ..Settings::default() };
        assert_eq!(Wishes::new(&own, Some(&u)).look(true).opacity, 100, "Eclipse's own choice goes first");
        assert_eq!(Wishes::new(&settings, None).look(true), Look { opacity: settings.opacity, shade: None, blur: false });
    }

    #[test]
    fn the_other_settings_are_followed_until_switched_off() {
        let u = umbra(r#"{"bars":{"shape":{"corners":50},"motion":"off"},"files":{"start":"last","oneClick":true}}"#, "");
        let mut settings = Settings::default();
        let w = Wishes::new(&settings, Some(&u));
        assert!(w.follows() && w.corners() == 0.5 && !w.animations() && w.one_click() && w.start() == StartLocation::LastVisited);
        settings.follow_umbra = false;
        let w = Wishes::new(&settings, Some(&u));
        assert!(!w.follows() && w.corners() == 1.0 && w.animations() && !w.one_click() && w.start() == settings.start_location);
    }

    #[test]
    fn missing_and_broken_files_do_no_harm() {
        let dir = std::env::temp_dir().join(format!("eclipse_umbra_{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let (config, glass) = (dir.join("config.json"), dir.join("glass.json"));
        let mut known = None;
        refresh_from(&mut known, &config, &glass);
        assert_eq!(known, None);
        std::fs::write(&config, r#"{"bars":{"glass":{"style":"dark"}}}"#).unwrap();
        std::fs::write(&glass, "not json").unwrap();
        refresh_from(&mut known, &config, &glass);
        assert!(known.as_ref().is_some_and(|u| u.glass == Glass::Dark && u.shade.is_none()));
        std::fs::write(&config, r#"{"bars":{"glass""#).unwrap();
        refresh_from(&mut known, &config, &glass);
        assert!(known.as_ref().is_some_and(|u| u.glass == Glass::Dark), "half a file changes nothing");
        // Values of the wrong kind fall back to Umbra's defaults
        std::fs::write(&config, r#"{"bars":[1],"files":"x"}"#).unwrap();
        refresh_from(&mut known, &config, &glass);
        assert!(known.as_ref().is_some_and(|u| u.glass == Glass::Frosted && u.motion));
        std::fs::remove_dir_all(&dir).unwrap();
        refresh_from(&mut known, &config, &glass);
        assert_eq!(known, None);
    }
}
