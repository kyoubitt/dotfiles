//! Putting the sidebar's rows in another order by dragging them. The places at the top and the
//! folders below them trade rows freely; drives stay among drives, pinned folders among pins.
use super::*;

pub(super) struct RowDrag {
    pub id: egui::Id,
    /// How far below its top the row was picked up.
    grab: f32,
}

/// A place as the sidebar drew it.
pub(super) struct Row {
    pub place: usize,
    pub section: usize,
    /// Its slot in the list, which the row itself may be on its way to.
    pub rect: egui::Rect,
    pub id: egui::Id,
}

/// What a place goes by in the saved order: its built-in name, or its device.
pub(super) fn place_key(place: &Place) -> String {
    match (&place.builtin, &place.drive) {
        (Some(builtin), _) => format!("{builtin:?}"),
        (_, Some(drive)) => drive.dev.clone(),
        _ => place.path.to_string_lossy().into_owned(),
    }
}

/// How far from its slot to draw the next row: under the pointer while it is dragged, otherwise
/// on its way to the slot.
pub(super) fn row_shift(ui: &egui::Ui, id: egui::Id, list_top: f32, drag: Option<&RowDrag>) -> egui::Vec2 {
    let slot = ui.cursor().top();
    let held = drag.filter(|d| d.id == id).and_then(|d| Some(ui.input(|i| i.pointer.latest_pos())?.y - d.grab));
    let top = match held {
        Some(top) => {
            material::reset_anim(ui.ctx(), id, top - list_top);
            top
        }
        None => list_top + material::animate_value(ui.ctx(), id, slot - list_top, material::GLIDE),
    };
    egui::vec2(0.0, top - slot)
}

/// Remember the row a drag starts on.
pub(super) fn pick_up(ui: &egui::Ui, resp: &egui::Response, id: egui::Id, drag: &mut Option<RowDrag>) {
    if resp.drag_started_by(egui::PointerButton::Primary)
        && let Some(press) = ui.input(|i| i.pointer.press_origin())
    {
        *drag = Some(RowDrag { id, grab: press.y - resp.rect.top() });
    }
}

/// The shapes of the row being dragged, to be drawn again over the rows after it.
pub(super) type Lifted = std::ops::Range<usize>;

/// Draws a row `way` from its slot. The one being dragged gets a card under it and is reported in `lifted`.
pub(super) fn row(ui: &mut egui::Ui, theme: &SerpantinumTheme, way: egui::Vec2, held: bool, lifted: &mut Option<Lifted>, add: impl FnOnce(&mut egui::Ui) -> egui::Response) -> egui::Response {
    let end = |ui: &egui::Ui| ui.ctx().graphics(|g| g.get(ui.layer_id()).map_or(0, |list| list.next_idx().0));
    let first = end(ui);
    let resp = material::displaced(ui, way, egui::Pos2::ZERO, 1.0, 1.0, |ui| {
        let card = ui.painter().add(egui::Shape::Noop);
        let resp = add(ui);
        if held {
            ui.painter().set(card, egui::Shape::rect_filled(material::snap(ui.painter(), resp.rect), material::radius_md(), theme.surface0.to_opaque()));
        }
        resp
    });
    if held {
        *lifted = Some(first..end(ui));
    }
    resp
}

/// Moves the dragged row's shapes to the end of the layer, so it passes over the others.
pub(super) fn raise(ui: &egui::Ui, lifted: Lifted) {
    ui.ctx().graphics_mut(|g| {
        let list = g.entry(ui.layer_id());
        for i in lifted {
            let mut taken = None;
            list.mutate_shape(egui::layers::ShapeIdx(i), |s| {
                taken = Some(s.clone());
                s.shape = egui::Shape::Noop;
            });
            if let Some(shape) = taken {
                let at = list.add(shape.clip_rect, egui::Shape::Noop);
                list.mutate_shape(at, |s| *s = shape);
            }
        }
    });
}

impl EclipseApp {
    /// The places of each section (top, folders, drives) as indexes into `places`, in the user's
    /// order. A place the order does not name comes after those it does.
    pub(super) fn arranged_places(&self) -> [Vec<usize>; 3] {
        let order = &self.settings.sidebar_order;
        let mut found: [Vec<(usize, usize)>; 3] = Default::default();
        for (idx, place) in self.places.iter().enumerate() {
            let key = place_key(place);
            let rank = |section: usize| order[section].iter().position(|k| *k == key);
            let (section, rank) = match place.group {
                PlaceGroup::Devices => (2, rank(2)),
                group => match (rank(0), rank(1)) {
                    (Some(at), _) => (0, Some(at)),
                    (_, Some(at)) => (1, Some(at)),
                    _ => (usize::from(group == PlaceGroup::Folders), None),
                },
            };
            found[section].push((rank.unwrap_or(usize::MAX), idx));
        }
        found.map(|mut places| {
            places.sort_by_key(|(rank, _)| *rank);
            places.into_iter().map(|(_, idx)| idx).collect()
        })
    }

    /// Move the dragged row to the slot the pointer is over.
    pub(super) fn drag_place(&mut self, arranged: &[Vec<usize>; 3], rows: &[Row], pointer_y: f32) {
        let Some(drag) = &self.row_drag else { return };
        let Some(held) = rows.iter().find(|r| r.id == drag.id) else { return };
        // Past either end counts as the row at that end
        let (Some(first), Some(last)) = (rows.first(), rows.last()) else { return };
        let y = pointer_y.clamp(first.rect.top(), last.rect.bottom() - 1.0);
        let Some(over) = rows.iter().find(|r| y >= r.rect.top() && y < r.rect.bottom()) else { return };
        let alone = rows.iter().filter(|r| r.section == held.section).count() == 1;
        // An emptied section would leave nowhere to drop a row back into it
        if over.place == held.place || over.section != held.section && (alone || over.section == 2 || held.section == 2) {
            return;
        }
        self.move_place(arranged, held.place, over.place);
    }

    /// Put place `from` where place `to` is: after it when it comes from above in the same section.
    fn move_place(&mut self, arranged: &[Vec<usize>; 3], from: usize, to: usize) {
        let mut order = arranged.clone();
        let spot = |order: &[Vec<usize>; 3], place: usize| order.iter().enumerate().find_map(|(s, list)| Some((s, list.iter().position(|p| *p == place)?)));
        let (Some(old), Some(new)) = (spot(&order, from), spot(&order, to)) else { return };
        order[old.0].remove(old.1);
        // Taking it out moved the rest up, so the same index is now one further down
        order[new.0].insert(new.1, from);
        let mut keys = order.map(|list| list.into_iter().map(|i| place_key(&self.places[i])).collect::<Vec<_>>());
        // Drives that are unplugged and folders that are gone for now keep their turn at the end
        for (section, old) in self.settings.sidebar_order.iter().enumerate() {
            for key in old {
                if !keys.iter().flatten().any(|k| k == key) {
                    keys[section].push(key.clone());
                }
            }
        }
        self.settings.sidebar_order = keys;
        self.persist_settings();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn app(name: &str) -> (EclipseApp, PathBuf) {
        let work = std::env::temp_dir().join(format!("eclipse_order_{name}_{}", std::process::id()));
        std::fs::create_dir_all(&work).unwrap();
        let mut app = EclipseApp::new(work.clone(), SerpantinumTheme::default(), Settings::default(), &egui::Context::default());
        let place = |name: &str, group, id| Place { builtin: Some(id), ..Place::new(name, work.join(name), icons::FOLDER, group) };
        app.places = vec![
            place("Home", PlaceGroup::Main, SidebarPlace::Home),
            place("Trash", PlaceGroup::Main, SidebarPlace::Trash),
            place("Desktop", PlaceGroup::Folders, SidebarPlace::Desktop),
            place("Music", PlaceGroup::Folders, SidebarPlace::Music),
            place("Videos", PlaceGroup::Folders, SidebarPlace::Videos),
            place("Computer", PlaceGroup::Devices, SidebarPlace::Computer),
        ];
        (app, work)
    }

    /// Slots 40 tall, one after the other, as the sidebar would draw them.
    fn rows(app: &EclipseApp) -> Vec<Row> {
        let mut top = 0.0;
        let mut rows = Vec::new();
        for (section, list) in app.arranged_places().iter().enumerate() {
            for &place in list {
                let rect = egui::Rect::from_min_size(egui::pos2(0.0, top), egui::vec2(200.0, 40.0));
                rows.push(Row { place, section, rect, id: egui::Id::unique(place_key(&app.places[place])) });
                top += 40.0;
            }
        }
        rows
    }

    fn drag(app: &mut EclipseApp, key: &str, y: f32) {
        app.row_drag = Some(RowDrag { id: egui::Id::unique(key.to_owned()), grab: 0.0 });
        // The pointer rests: a row must settle, not hop back and forth
        for _ in 0..4 {
            let (arranged, rows) = (app.arranged_places(), rows(app));
            app.drag_place(&arranged, &rows, y);
        }
        let settled = app.arranged_places();
        let rows = rows(app);
        app.drag_place(&settled, &rows, y);
        assert_eq!(app.arranged_places(), settled, "{key} keeps moving");
    }

    fn names(app: &EclipseApp) -> [Vec<String>; 3] {
        app.arranged_places().map(|l| l.into_iter().map(|i| app.places[i].name.clone()).collect())
    }

    #[test]
    fn rows_are_dragged_into_another_order() {
        let (mut app, work) = app("drag");
        assert_eq!(names(&app), [vec!["Home", "Trash"], vec!["Desktop", "Music", "Videos"], vec!["Computer"]]);
        drag(&mut app, "Videos", 90.0);
        assert_eq!(names(&app)[1], ["Videos", "Desktop", "Music"]);
        drag(&mut app, "Videos", 170.0);
        assert_eq!(names(&app)[1], ["Desktop", "Music", "Videos"]);
        // Across the divider, and past the very top
        drag(&mut app, "Music", -50.0);
        assert_eq!(names(&app), [vec!["Music", "Home", "Trash"], vec!["Desktop", "Videos"], vec!["Computer"]]);
        // Folders stay out of the drives, and drives out of the folders
        let before = names(&app);
        drag(&mut app, "Computer", 10.0);
        assert_eq!(names(&app), before);
        drag(&mut app, "Desktop", 220.0);
        assert_eq!(names(&app)[2], ["Computer"]);
        let _ = std::fs::remove_dir_all(&work);
    }

    #[test]
    fn the_last_row_of_a_section_stays_and_new_places_come_last() {
        let (mut app, work) = app("last");
        drag(&mut app, "Trash", 90.0);
        assert_eq!(names(&app)[0], ["Home"]);
        drag(&mut app, "Home", 130.0);
        assert_eq!(names(&app)[0], ["Home"]);
        // Music goes away and comes back; a place the order has never seen follows the others
        let order = app.settings.sidebar_order.clone();
        let json = serde_json::to_string(&app.settings).unwrap();
        assert_eq!(serde_json::from_str::<Settings>(&json).unwrap().sidebar_order, order);
        let new = Place { builtin: Some(SidebarPlace::Pictures), ..Place::new("Pictures", work.join("p"), icons::FOLDER, PlaceGroup::Folders) };
        app.places.insert(0, new);
        assert_eq!(names(&app)[1].last().unwrap(), "Pictures");
        let _ = std::fs::remove_dir_all(&work);
    }
}
