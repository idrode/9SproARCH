//! ModemManager over D-Bus: calls and SMS.

use std::collections::HashMap;
use std::time::Duration;
use zbus::blocking::{connection::Builder, Connection};
use zbus::zvariant::{OwnedObjectPath, OwnedValue, Value};

const MM: &str = "org.freedesktop.ModemManager1";
const ROOT: &str = "/org/freedesktop/ModemManager1";
pub const VOICE: &str = "org.freedesktop.ModemManager1.Modem.Voice";
pub const CALL: &str = "org.freedesktop.ModemManager1.Call";
pub const MESSAGING: &str = "org.freedesktop.ModemManager1.Modem.Messaging";
pub const SMS: &str = "org.freedesktop.ModemManager1.Sms";
pub const MODEM: &str = "org.freedesktop.ModemManager1.Modem";
const GPP: &str = "org.freedesktop.ModemManager1.Modem.Modem3gpp";

type Props = HashMap<String, OwnedValue>;

pub mod state {
    pub const DIALING: i32 = 1;
    pub const RINGING_OUT: i32 = 2;
    pub const RINGING_IN: i32 = 3;
    pub const ACTIVE: i32 = 4;
    pub const HELD: i32 = 5;
    pub const WAITING: i32 = 6;
    pub const TERMINATED: i32 = 7;
}

#[derive(Clone, Debug)]
pub struct Call {
    pub path: String,
    pub number: String,
    pub state: i32,
    pub incoming: bool,
}

pub struct Sms {
    pub path: String,
    pub number: String,
    pub text: String,
    pub time: String,
}

#[derive(Default, Clone, PartialEq)]
pub struct Radio {
    pub modem: bool,
    /// MM_MODEM_STATE: 2 = locked, 8 or more = registered
    pub state: i32,
    pub operator: String,
}

/// `slow` for what waits for the network (send, dial).
pub fn connect(slow: bool) -> zbus::Result<Connection> {
    Builder::system()?.method_timeout(Duration::from_secs(if slow { 150 } else { 20 })).build()
}

fn text(p: &Props, k: &str) -> String {
    p.get(k).and_then(|v| <&str>::try_from(v).ok()).unwrap_or_default().to_string()
}
fn int(p: &Props, k: &str) -> i32 {
    p.get(k).and_then(|v| i32::try_from(v).ok().or_else(|| u32::try_from(v).ok().map(|x| x as i32))).unwrap_or(0)
}

fn props(c: &Connection, path: &str, iface: &str) -> zbus::Result<Props> {
    c.call_method(Some(MM), path, Some("org.freedesktop.DBus.Properties"), "GetAll", &(iface,))?.body().deserialize()
}

fn first(c: &Connection) -> zbus::Result<Option<(String, HashMap<String, Props>)>> {
    let r = c.call_method(Some(MM), ROOT, Some("org.freedesktop.DBus.ObjectManager"), "GetManagedObjects", &())?;
    let all: HashMap<OwnedObjectPath, HashMap<String, Props>> = r.body().deserialize()?;
    Ok(all.into_iter().find(|(_, i)| i.contains_key(MODEM)).map(|(p, i)| (p.to_string(), i)))
}

fn path(c: &Connection) -> zbus::Result<String> {
    first(c)?.map(|m| m.0).ok_or_else(|| zbus::Error::Failure("no hay módem".into()))
}

pub fn radio(c: &Connection) -> Radio {
    match first(c) {
        Ok(Some((_, i))) => Radio {
            modem: true,
            state: i.get(MODEM).map(|p| int(p, "State")).unwrap_or(0),
            operator: i.get(GPP).map(|p| text(p, "OperatorName")).unwrap_or_default(),
        },
        _ => Radio::default(),
    }
}

pub fn calls(c: &Connection) -> zbus::Result<Vec<Call>> {
    let Some((m, _)) = first(c)? else { return Ok(Vec::new()) };
    let list: Vec<OwnedObjectPath> = c.call_method(Some(MM), m.as_str(), Some(VOICE), "ListCalls", &())?.body().deserialize()?;
    // one that goes away meanwhile is over
    Ok(list.iter().filter_map(|p| {
        let v = props(c, p.as_str(), CALL).ok()?;
        Some(Call {
            path: p.to_string(),
            number: text(&v, "Number"),
            state: int(&v, "State"),
            incoming: int(&v, "Direction") == 1,
        })
    }).collect())
}

pub fn forget_call(c: &Connection, call: &str) {
    if let (Ok(m), Ok(p)) = (path(c), OwnedObjectPath::try_from(call)) {
        let _ = c.call_method(Some(MM), m.as_str(), Some(VOICE), "DeleteCall", &(p,));
    }
}

/// "Accept", "Hangup" or "Start" on a call.
pub fn call(c: &Connection, call: &str, what: &str) -> zbus::Result<()> {
    c.call_method(Some(MM), call, Some(CALL), what, &()).map(drop)
}
pub fn dtmf(c: &Connection, call: &str, key: &str) -> zbus::Result<()> {
    c.call_method(Some(MM), call, Some(CALL), "SendDtmf", &(key,)).map(drop)
}
/// "HangupAndAccept" (ends the one in progress, takes the waiting one) or "HangupAll".
pub fn voice(c: &Connection, what: &str) -> zbus::Result<()> {
    c.call_method(Some(MM), path(c)?.as_str(), Some(VOICE), what, &()).map(drop)
}

pub fn dial(c: &Connection, number: &str) -> zbus::Result<()> {
    let m = path(c)?;
    let p: HashMap<&str, Value> = HashMap::from([("number", Value::from(number))]);
    let new: OwnedObjectPath = c.call_method(Some(MM), m.as_str(), Some(VOICE), "CreateCall", &(p,))?.body().deserialize()?;
    call(c, new.as_str(), "Start").inspect_err(|_| forget_call(c, new.as_str()))
}

/// The SMS received and complete that the modem holds.
pub fn inbox(c: &Connection) -> zbus::Result<Vec<Sms>> {
    let Some((m, _)) = first(c)? else { return Ok(Vec::new()) };
    let list: Vec<OwnedObjectPath> = c.call_method(Some(MM), m.as_str(), Some(MESSAGING), "List", &())?.body().deserialize()?;
    Ok(list.iter().filter_map(|p| {
        let v = props(c, p.as_str(), SMS).ok()?;
        // state 3 = received; PDU type 1 = a message (not a delivery report)
        (int(&v, "State") == 3 && int(&v, "PduType") == 1).then(|| Sms {
            path: p.to_string(),
            number: text(&v, "Number"),
            text: text(&v, "Text"),
            time: text(&v, "Timestamp"),
        })
    }).collect())
}

pub fn forget_sms(c: &Connection, sms: &str) -> zbus::Result<()> {
    let p = OwnedObjectPath::try_from(sms).map_err(zbus::Error::Variant)?;
    c.call_method(Some(MM), path(c)?.as_str(), Some(MESSAGING), "Delete", &(p,)).map(drop)
}

pub fn send(c: &Connection, number: &str, body: &str) -> zbus::Result<()> {
    let m = path(c)?;
    let p: HashMap<&str, Value> = HashMap::from([("number", Value::from(number)), ("text", Value::from(body))]);
    let new: OwnedObjectPath = c.call_method(Some(MM), m.as_str(), Some(MESSAGING), "Create", &(p,))?.body().deserialize()?;
    let r = c.call_method(Some(MM), new.as_str(), Some(SMS), "Send", &()).map(drop);
    let _ = forget_sms(c, new.as_str());
    r
}

/// What to listen to.
pub fn rules() -> Vec<String> {
    let mut v: Vec<String> = [VOICE, CALL, MESSAGING, MODEM].iter()
        .map(|i| format!("type='signal',sender='{MM}',interface='{i}'")).collect();
    v.extend([CALL, SMS].iter().map(|i| format!(
        "type='signal',sender='{MM}',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',arg0='{i}'")));
    v.push(format!("type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0='{MM}'"));
    v
}
