//! `LockItem`: an item of the lock screen in QML, drawn by the code that the
//! lock screen itself uses (rust/nx769j-scene). It takes the item as JSON.

use std::pin::Pin;
use std::time::Instant;

use cxx_qt::CxxQtType;
use cxx_qt_lib::{QImage, QImageFormat, QPainter, QRect, QString};
use nx769j_scene::{Ink, Item, Painter};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!(<QtQuick/QQuickPaintedItem>);
        type QQuickPaintedItem;
        include!("cxx-qt-lib/qpainter.h");
        type QPainter = cxx_qt_lib::QPainter;
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    unsafe extern "RustQt" {
        #[qobject]
        #[base = QQuickPaintedItem]
        #[qml_element]
        /// what is drawn, without its movements
        #[qproperty(f64, box_w)]
        #[qproperty(f64, box_h)]
        /// how far from the centre it draws
        #[qproperty(f64, reach_w)]
        #[qproperty(f64, reach_h)]
        type LockItem = super::LockItemRust;

        /// takes the item to draw
        #[qinvokable]
        fn put(self: Pin<&mut LockItem>, json: &QString, neo: bool);
        /// draws it again if it is time to
        #[qinvokable]
        fn step(self: Pin<&mut LockItem>);
        /// its movements from the start
        #[qinvokable]
        fn restart(self: Pin<&mut LockItem>);

        #[cxx_override]
        unsafe fn paint(self: Pin<&mut LockItem>, painter: *mut QPainter);
        #[inherit]
        fn update(self: Pin<&mut LockItem>);
    }

    // without arguments: a QQuickItem wants no QObject as its parent
    impl cxx_qt::Constructor<()> for LockItem {}
}

pub struct LockItemRust {
    box_w: f64,
    box_h: f64,
    reach_w: f64,
    reach_h: f64,
    painter: Option<Painter>,
    neo: bool,
    start: Instant,
    /// Seconds from the start to the next picture.
    due: f64,
}

impl Default for LockItemRust {
    fn default() -> Self {
        LockItemRust { box_w: 1.0, box_h: 1.0, reach_w: 1.0, reach_h: 1.0, painter: None, neo: false, start: Instant::now(), due: 0.0 }
    }
}

impl cxx_qt::Constructor<()> for qobject::LockItem {
    type NewArguments = ();
    type BaseArguments = ();
    type InitializeArguments = ();
    fn route_arguments(_: ()) -> ((), (), ()) {
        ((), (), ())
    }
    fn new(_: ()) -> LockItemRust {
        LockItemRust::default()
    }
}

/// Pixels for each logical one, as on the phone's screen.
const SCALE: f64 = 2.0;

impl qobject::LockItem {
    fn put(mut self: Pin<&mut Self>, json: &QString, neo: bool) {
        let Ok(item) = serde_json::from_str::<Item>(&json.to_string()) else { return };
        {
            let mut r = self.as_mut().rust_mut();
            let r = &mut *r;
            r.neo = neo;
            r.due = 0.0;
            match &mut r.painter {
                Some(p) => {
                    // another movement: seen from its start
                    if p.item().fx != item.fx { r.start = Instant::now() }
                    p.set(&item);
                }
                None => r.painter = Some(Painter::new(&item)),
            }
        }
        self.measure();
    }

    fn measure(mut self: Pin<&mut Self>) {
        let Some((size, reach)) = self.rust().painter.as_ref().map(|p| (p.size(), p.reach())) else { return };
        self.as_mut().set_box_w(size.0);
        self.as_mut().set_box_h(size.1);
        self.as_mut().set_reach_w(reach.0);
        self.as_mut().set_reach_h(reach.1);
        self.update();
    }

    fn step(mut self: Pin<&mut Self>) {
        let t = self.rust().start.elapsed().as_secs_f64();
        let changed = {
            let mut r = self.as_mut().rust_mut();
            let r = &mut *r;
            let Some(p) = &mut r.painter else { return };
            let changed = p.tick();
            if !changed && t < r.due {
                return;
            }
            r.due = p.next(t).map_or(f64::MAX, |n| t + n);
            changed
        };
        if changed { self.measure() } else { self.update() }
    }

    fn restart(mut self: Pin<&mut Self>) {
        {
            let mut r = self.as_mut().rust_mut();
            r.start = Instant::now();
            r.due = 0.0;
        }
        self.update();
    }

    unsafe fn paint(self: Pin<&mut Self>, painter: *mut QPainter) {
        let r = self.rust();
        let Some(p) = &r.painter else { return };
        let (rx, ry) = (r.reach_w, r.reach_h);
        let (w, h) = ((rx * 2.0 * SCALE) as i32, (ry * 2.0 * SCALE) as i32);
        let Some(img) = picture(p, (w, h), r.start.elapsed().as_secs_f64(), Ink::of(r.neo)) else { return };
        // SAFETY: Qt gives a painter that lives for this call
        if let Some(painter) = unsafe { painter.as_mut() } {
            unsafe { Pin::new_unchecked(painter) }.draw_image(&QRect::new(0, 0, (rx * 2.0) as i32, (ry * 2.0) as i32), &img);
        }
    }
}

fn picture(p: &Painter, (w, h): (i32, i32), t: f64, ink: Ink) -> Option<QImage> {
    let mut s = cairo::ImageSurface::create(cairo::Format::ARgb32, w, h).ok()?;
    {
        let cr = cairo::Context::new(&s).ok()?;
        cr.scale(SCALE, SCALE);
        cr.translate(w as f64 / SCALE / 2.0, h as f64 / SCALE / 2.0);
        p.draw(&cr, t, ink);
    }
    let px = s.data().ok()?.to_vec(); // rows of w * 4: no padding at 32 bits
    // SAFETY: cairo's ARGB32 is this format, and the size is the surface's
    Some(unsafe { QImage::from_raw_bytes(px, w, h, QImageFormat::Format_ARGB32_Premultiplied) })
}
