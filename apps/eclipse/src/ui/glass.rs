//! Soft glass: controls that belong together share one rounded pill, and the sidebar's sections
//! stand under bold headings. The pills are a thin film of the text's colour, so they suit any wallpaper and look.
use eframe::egui::{self, Color32, CornerRadius, Pos2, Rect, Vec2};

use super::material::{self, FxSpec};
use super::theme::SerpantinumTheme;

/// How far a button's own fill stays inside the pill around it.
const INSET: f32 = 3.0;
/// The wide buttons of a group, and the narrow arrow that hangs from one.
pub const CELL: f32 = 38.0;
pub const ARROW: f32 = 26.0;
/// How far a section's rows stand in from its heading, and the space above the next heading.
const STEP_IN: i8 = 6;
const SECTION_GAP: f32 = 10.0;
const HEADING_HEIGHT: f32 = 26.0;
/// A drive's row: its name, how full it is, and what is left.
const DRIVE_HEIGHT: f32 = 60.0;
const METER: f32 = 6.0;

pub fn film(theme: &SerpantinumTheme) -> Color32 {
    theme.with_alpha(theme.text, if theme.light { 26 } else { 18 })
}

pub fn film_high(theme: &SerpantinumTheme) -> Color32 {
    theme.with_alpha(theme.text, if theme.light { 44 } else { 34 })
}

/// The rounding of a pill: round ends at the usual corners, square ones where those are set.
pub fn round(rect: Rect) -> CornerRadius {
    CornerRadius::same((f32::from(material::radius_md()) * 1.8).min(rect.height() / 2.0).round() as u8)
}

/// The pill that `width` of buttons to come will stand on.
pub fn group(ui: &egui::Ui, width: f32, theme: &SerpantinumTheme) {
    let rect = Rect::from_min_size(Pos2::new(ui.cursor().left(), ui.max_rect().center().y - material::CONTROL_HEIGHT / 2.0), Vec2::new(width, material::CONTROL_HEIGHT));
    ui.painter().rect_filled(material::snap(ui.painter(), rect), round(rect), film(theme));
}

/// What a button of a group shows: greyed out, plain, or lit while what it switches is on.
#[derive(Clone, Copy, PartialEq)]
pub enum Lamp {
    Off,
    Plain,
    Lit,
}

pub fn button(ui: &mut egui::Ui, id: impl std::hash::Hash + std::fmt::Debug, icon: &str, width: f32, lamp: Lamp, tip: &str, theme: &SerpantinumTheme) -> egui::Response {
    let usable = lamp != Lamp::Off;
    let (rect, response) = ui.allocate_exact_size(Vec2::new(width, material::CONTROL_HEIGHT), if usable { egui::Sense::click() } else { egui::Sense::hover() });
    let id = ui.make_persistent_id(id);
    let fx = material::fx(ui, id, &response, usable, &FxSpec::CLICK);
    let lit = material::animate(ui.ctx(), id.with("lit"), lamp == Lamp::Lit);
    let on = material::animate(ui.ctx(), id.with("usable"), usable);

    let spot = material::scaled(rect.shrink(INSET), fx.scale);
    let fill = material::lerp_color(Color32::TRANSPARENT, film_high(theme), fx.hover.max(fx.press));
    material::paint_fill(ui.painter(), spot, round(spot), material::lerp_color(fill, theme.tint(60), lit), &fx);
    let color = material::lerp_color(material::lerp_color(theme.subtext0, theme.text, fx.hover), theme.mauve, lit);
    let size = if width < CELL { material::ICON_XS } else { material::ICON_MD };
    material::paint_icon(ui.painter(), rect.center(), icon, size * material::icon_swap(ui.ctx(), id, icon), color.gamma_multiply(0.35 + 0.65 * on));
    response.on_hover_text(tip)
}

/// The search button at the top of the sidebar, wide enough to say what it is.
pub fn search_pill(ui: &mut egui::Ui, rect: Rect, icon: &str, label: &str, tip: &str, theme: &SerpantinumTheme) -> egui::Response {
    let id = ui.make_persistent_id("search_pill");
    let response = ui.interact(rect, id, egui::Sense::click());
    let fx = material::fx(ui, id, &response, true, &FxSpec::ROW);
    material::paint_fill(ui.painter(), rect, round(rect), material::lerp_color(film(theme), film_high(theme), fx.hover), &fx);
    let color = material::lerp_color(theme.subtext0, theme.text, fx.hover);
    material::paint_icon(ui.painter(), Pos2::new(rect.left() + 20.0, rect.center().y), icon, material::ICON_MD, color);
    material::paint_label(ui, rect.left() + 40.0, rect.center().y, label, material::FONT_BODY, color, rect.width() - 50.0);
    response.on_hover_text(tip)
}

/// The bold name over a section of the sidebar.
pub fn heading(ui: &mut egui::Ui, name: &str, first: bool, theme: &SerpantinumTheme) {
    if !first {
        ui.add_space(SECTION_GAP);
    }
    let (rect, _) = ui.allocate_exact_size(Vec2::new(ui.available_width(), HEADING_HEIGHT), egui::Sense::hover());
    let font = egui::FontId::new(material::FONT_BODY, egui::FontFamily::Name(super::fonts::BOLD.into()));
    let mut job = egui::text::LayoutJob::simple_singleline(name.to_owned(), font, theme.text);
    job.wrap = egui::text::TextWrapping::truncate_at_width(rect.width() - 16.0);
    let galley = ui.painter().layout_job(job);
    ui.painter().galley(Pos2::new(rect.left() + 8.0, rect.center().y - galley.size().y / 2.0), galley, theme.text);
}

/// The rows under a heading.
pub fn section<R>(ui: &mut egui::Ui, add: impl FnOnce(&mut egui::Ui) -> R) -> R {
    egui::Frame::new().inner_margin(egui::Margin { left: STEP_IN, ..egui::Margin::ZERO }).show(ui, add).inner
}

/// How much of something is used, as a rounded bar; nearly full shows in red.
pub fn meter(painter: &egui::Painter, at: Pos2, width: f32, used: f32, theme: &SerpantinumTheme) {
    let track = Rect::from_min_size(at - Vec2::new(0.0, METER / 2.0), Vec2::new(width.max(0.0), METER));
    painter.rect_filled(track, material::full(track), theme.with_alpha(theme.text, 38));
    let used = used.clamp(0.0, 1.0);
    if used > 0.0 {
        let color = material::lerp_color(theme.mauve, theme.red, ((used - 0.85) / 0.1).clamp(0.0, 1.0));
        // Never shorter than it is thick, so even a little shows as a dot
        painter.rect_filled(track.with_max_x(track.left() + (track.width() * used).max(METER.min(track.width()))), material::full(track), color);
    }
}

/// How full a drive is, and in words what is left on it.
pub struct Room {
    pub used: f32,
    pub left: String,
}

/// A drive in the sidebar.
#[allow(clippy::too_many_arguments)]
pub fn drive_row(ui: &mut egui::Ui, id: impl std::hash::Hash + std::fmt::Debug, icon: &str, tint: Option<Color32>, name: &str, room: &Room, selected: bool, trailing: f32, theme: &SerpantinumTheme) -> egui::Response {
    let (rect, response) = ui.allocate_exact_size(Vec2::new(ui.available_width(), DRIVE_HEIGHT), egui::Sense::click_and_drag());
    let id = ui.make_persistent_id(id);
    let fx = material::fx(ui, id, &response, true, &FxSpec::ROW);
    let on = material::animate(ui.ctx(), id.with("sel"), selected);
    material::paint_selection(ui.painter(), rect, 1.0, theme, &fx, on);

    let color = material::lerp_color(theme.subtext0, theme.text, fx.hover.max(on));
    let icon_color = tint.unwrap_or(material::lerp_color(color, theme.mauve, on));
    material::paint_icon(ui.painter(), Pos2::new(rect.left() + material::INSET_ICON, rect.center().y), icon, material::ICON_MD, icon_color);
    let (left, y) = (rect.left() + material::INSET_LABEL, rect.center().y);
    let width = rect.width() - material::INSET_LABEL - 14.0 - trailing;
    material::paint_label(ui, left, y - 15.0, name, material::FONT_BODY, color, width);
    meter(ui.painter(), Pos2::new(left, y + 1.0), width, room.used, theme);
    material::paint_label(ui, left, y + 16.0, &room.left, material::FONT_CAPTION, theme.subtext1, width);
    response
}
