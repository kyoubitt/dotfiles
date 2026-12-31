//! Asks the compositor to blur what is behind the window (`ext-background-effect-v1`), for the
//! frosted look. Compositors without it, and X11, simply never blur.
use raw_window_handle::{HasDisplayHandle, HasWindowHandle, RawDisplayHandle, RawWindowHandle};
use wayland_backend::client::{Backend, ObjectId};
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_compositor::WlCompositor, wl_region::WlRegion, wl_registry::WlRegistry, wl_surface::WlSurface};
use wayland_client::{Connection, Dispatch, Proxy, QueueHandle, WEnum, delegate_noop};
use wayland_protocols::ext::background_effect::v1::client::ext_background_effect_manager_v1::{self as manager, Capability, ExtBackgroundEffectManagerV1};
use wayland_protocols::ext::background_effect::v1::client::ext_background_effect_surface_v1::ExtBackgroundEffectSurfaceV1;

/// Wider and taller than any window: the compositor cuts the region to the window's size.
const EVERYWHERE: i32 = 32_768;

#[derive(Default)]
struct State {
    blurs: bool,
}

struct Parts {
    connection: Connection,
    qh: QueueHandle<State>,
    compositor: WlCompositor,
    effect: ExtBackgroundEffectSurfaceV1,
}

pub struct Backdrop {
    /// Never freed: the display belongs to winit, which may have closed it by the time the app goes.
    parts: &'static Parts,
    on: bool,
}

impl Backdrop {
    /// `None` where the compositor cannot blur behind a window.
    pub fn new<W: HasWindowHandle + HasDisplayHandle>(window: &W) -> Option<Self> {
        let RawDisplayHandle::Wayland(display) = window.display_handle().ok()?.as_raw() else { return None };
        let RawWindowHandle::Wayland(surface) = window.window_handle().ok()?.as_raw() else { return None };
        // SAFETY: both pointers come from the live window winit created; the display stays winit's
        let connection = Connection::from_backend(unsafe { Backend::from_foreign_display(display.display.as_ptr().cast()) });
        let id = unsafe { ObjectId::from_ptr(WlSurface::interface(), surface.surface.as_ptr().cast()) }.ok()?;
        let surface = WlSurface::from_id(&connection, id).ok()?;
        let (globals, mut queue) = registry_queue_init::<State>(&connection).ok()?;
        let qh = queue.handle();
        let compositor: WlCompositor = globals.bind(&qh, 1..=4, ()).ok()?;
        let manager: ExtBackgroundEffectManagerV1 = globals.bind(&qh, 1..=1, ()).ok()?;
        let mut state = State::default();
        queue.roundtrip(&mut state).ok()?;
        let effect = state.blurs.then(|| manager.get_background_effect(&surface, &qh, ()));
        // Nothing more is ever sent to this queue that matters
        std::mem::forget((globals, queue, manager));
        let effect = effect?;
        Some(Self { parts: Box::leak(Box::new(Parts { connection, qh, compositor, effect })), on: false })
    }

    /// Switches the blur; true when the window has to be drawn again for it to show.
    pub fn set(&mut self, on: bool) -> bool {
        if self.on == on {
            return false;
        }
        self.on = on;
        let Parts { connection, qh, compositor, effect } = self.parts;
        if on {
            let region = compositor.create_region(qh, ());
            region.add(0, 0, EVERYWHERE, EVERYWHERE);
            effect.set_blur_region(Some(&region));
            region.destroy();
        } else {
            effect.set_blur_region(None);
        }
        let _ = connection.flush();
        true
    }
}

impl Dispatch<ExtBackgroundEffectManagerV1, ()> for State {
    fn event(state: &mut Self, _: &ExtBackgroundEffectManagerV1, event: manager::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let manager::Event::Capabilities { flags } = event {
            state.blurs = matches!(flags, WEnum::Value(flags) if flags.contains(Capability::Blur));
        }
    }
}

impl Dispatch<WlRegistry, GlobalListContents> for State {
    fn event(_: &mut Self, _: &WlRegistry, _: wayland_client::protocol::wl_registry::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}

delegate_noop!(State: ignore WlCompositor);
delegate_noop!(State: ignore WlRegion);
delegate_noop!(State: ignore ExtBackgroundEffectSurfaceV1);
