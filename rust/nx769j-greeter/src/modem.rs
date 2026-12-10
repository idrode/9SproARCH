//! SIM lock state and the status bar's mobile network through ModemManager
//! (system bus).

use gtk::gio;
use gtk::glib::{self, Variant, VariantDict, VariantTy, prelude::ToVariant};

const MM_BUS: &str = "org.freedesktop.ModemManager1";
const MM_PATH: &str = "/org/freedesktop/ModemManager1";
const MM_MODEM: &str = "org.freedesktop.ModemManager1.Modem";
const MM_SIM: &str = "org.freedesktop.ModemManager1.Sim";
const MM_3GPP: &str = "org.freedesktop.ModemManager1.Modem.Modem3gpp";
pub const LOCK_SIM_PIN: u32 = 2;
pub const LOCK_SIM_PUK: u32 = 4;

/// The first modem's SIM lock.
#[derive(Clone, Debug)]
pub struct State {
    pub lock: u32,
    pub retries: Option<u32>,
    pub sim: String,
}

impl State {
    pub fn sim_locked(&self) -> bool {
        self.lock == LOCK_SIM_PIN || self.lock == LOCK_SIM_PUK
    }
}

fn bus() -> Result<gio::DBusConnection, glib::Error> {
    gio::bus_get_sync(gio::BusType::System, gio::Cancellable::NONE)
}

/// (modem props, 3gpp props) of the first modem, if any.
fn first_modem() -> Result<Option<(VariantDict, Option<VariantDict>)>, glib::Error> {
    let v = bus()?.call_sync(
        Some(MM_BUS), MM_PATH, "org.freedesktop.DBus.ObjectManager", "GetManagedObjects",
        None, Some(VariantTy::new("(a{oa{sa{sv}}})").unwrap()),
        gio::DBusCallFlags::NONE, 60000, gio::Cancellable::NONE)?;
    for obj in v.child_value(0).iter() {
        let (mut modem, mut gpp) = (None, None);
        for iface in obj.child_value(1).iter() {
            let props = VariantDict::new(Some(&iface.child_value(1)));
            match iface.child_value(0).str() {
                Some(MM_MODEM) => modem = Some(props),
                Some(MM_3GPP) => gpp = Some(props),
                _ => {}
            }
        }
        if let Some(m) = modem {
            return Ok(Some((m, gpp)));
        }
    }
    Ok(None)
}

fn get<T: glib::variant::FromVariant>(d: &VariantDict, key: &str) -> Option<T> {
    d.lookup_value(key, None).and_then(|v| v.get())
}

pub fn state() -> Option<State> {
    let (m, _) = first_modem().ok()??;
    let lock: u32 = get(&m, "UnlockRequired").unwrap_or(0);
    let retries = m.lookup_value("UnlockRetries", None).and_then(|r| {
        r.iter().find(|e| e.child_value(0).get::<u32>() == Some(lock))
            .and_then(|e| e.child_value(1).get::<u32>())
    });
    let sim = m.lookup_value("Sim", None).and_then(|v| v.str().map(String::from))
        .unwrap_or_else(|| "/".into());
    Some(State { lock, retries, sim })
}

/// ModemManager access technology bitmask to 2G/3G/4G/5G.
fn access_tech(bits: u32) -> &'static str {
    if bits & (1 << 15) != 0 {
        "5G"
    } else if bits & (1 << 14) != 0 {
        "4G"
    } else if bits & 0x3fe0 != 0 {
        "3G" // UMTS, HSDPA, HSUPA, HSPA, HSPA+, 1xRTT, EV-DO
    } else if bits & 0x1e != 0 {
        "2G" // GSM, GSM compact, GPRS, EDGE
    } else {
        ""
    }
}

/// The first modem as the status bar shows it.
#[derive(Clone, Debug, Default)]
pub struct Cell {
    /// Disabled or failed: the crossed-out signal glyph.
    pub off: bool,
    /// 0-100, 0 while not registered.
    pub quality: u32,
    /// "2G".."5G" while registered, "" otherwise.
    pub tech: &'static str,
    pub roaming: bool,
    /// Operator name, "SIM bloqueada" or "Sin servicio".
    pub operator: String,
}

pub fn cell() -> Result<Option<Cell>, glib::Error> {
    let Some((m, gpp)) = first_modem()? else { return Ok(None) };
    let state: i32 = get(&m, "State").unwrap_or(0);
    let lock: u32 = get(&m, "UnlockRequired").unwrap_or(0);
    let registered = state >= 8;
    let mut operator: String = gpp.as_ref().and_then(|g| get(g, "OperatorName")).unwrap_or_default();
    if lock == LOCK_SIM_PIN || lock == LOCK_SIM_PUK {
        operator = "SIM bloqueada".into();
    } else if operator.is_empty() && !registered {
        operator = "Sin servicio".into();
    }
    let quality = m.lookup_value("SignalQuality", None)
        .and_then(|v| v.child_value(0).get::<u32>()).unwrap_or(0);
    let reg: u32 = gpp.as_ref().and_then(|g| get(g, "RegistrationState")).unwrap_or(0);
    Ok(Some(Cell {
        off: state < 0 || state == 3,
        quality: if registered { quality } else { 0 },
        tech: if registered { access_tech(get(&m, "AccessTechnologies").unwrap_or(0)) } else { "" },
        roaming: reg == 5,
        operator,
    }))
}

pub fn send_pin(sim: &str, pin: &str) -> Result<(), glib::Error> {
    bus()?.call_sync(
        Some(MM_BUS), sim, MM_SIM, "SendPin", Some(&Variant::tuple_from_iter([pin.to_variant()])),
        None, gio::DBusCallFlags::NONE, 60000, gio::Cancellable::NONE)?;
    Ok(())
}
