//! What is kept: this phone's number in the push channel and the apps in it.
//! ~/.local/state/nx769j-push/state.json, only for the user: whoever has it
//! can receive (not read) the pushes.

use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::io::Write;
use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt};
use std::path::PathBuf;

pub type Res<T> = Result<T, Box<dyn std::error::Error + Send + Sync>>;

#[derive(Clone, Default, PartialEq)]
pub struct App {
    /// the sender's public key: the subscription is only good for that sender
    pub key: String,
    /// the name of the subscription in the channel, comes back in each push
    pub subtype: String,
    pub endpoint: String,
    pub private: String,
    pub public: String,
    pub auth: String,
}

#[derive(Default)]
pub struct State {
    pub id: u64,
    pub secret: u64,
    pub apps: BTreeMap<String, App>,
    /// pushes received that the server may not know we have
    pub got: Vec<String>,
}

fn dir() -> PathBuf {
    let base = std::env::var_os("XDG_STATE_HOME").map(PathBuf::from).unwrap_or_else(|| {
        PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".local/state")
    });
    base.join("nx769j-push")
}

impl State {
    pub fn load() -> Res<State> {
        let text = match std::fs::read_to_string(dir().join("state.json")) {
            Ok(t) => t,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(State::default()),
            Err(e) => return Err(e.into()),
        };
        let v: Value = serde_json::from_str(&text)?;
        let s = |v: &Value| v.as_str().unwrap_or_default().to_string();
        Ok(State {
            id: v["id"].as_u64().unwrap_or(0),
            secret: v["secret"].as_u64().unwrap_or(0),
            apps: v["apps"].as_object().into_iter().flatten().map(|(name, a)| {
                (name.clone(), App {
                    key: s(&a["key"]), subtype: s(&a["subtype"]), endpoint: s(&a["endpoint"]),
                    private: s(&a["private"]), public: s(&a["public"]), auth: s(&a["auth"]),
                })
            }).collect(),
            got: v["got"].as_array().into_iter().flatten().map(s).collect(),
        })
    }
    pub fn save(&self) -> Res<()> {
        let apps: serde_json::Map<String, Value> = self.apps.iter().map(|(n, a)| {
            (n.clone(), json!({ "key": a.key, "subtype": a.subtype, "endpoint": a.endpoint,
                "private": a.private, "public": a.public, "auth": a.auth }))
        }).collect();
        let v = json!({ "id": self.id, "secret": self.secret, "apps": apps, "got": self.got });
        let d = dir();
        std::fs::DirBuilder::new().recursive(true).mode(0o700).create(&d)?;
        let new = d.join("state.json.new");
        let mut f = std::fs::OpenOptions::new().write(true).create(true).truncate(true).mode(0o600).open(&new)?;
        f.write_all(v.to_string().as_bytes())?;
        f.sync_all()?;
        std::fs::rename(new, d.join("state.json"))?;
        Ok(())
    }
}
