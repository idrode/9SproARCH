//! Blocking client for greetd's JSON IPC (native-endian u32 length + JSON).

use serde_json::{Value, json};
use std::io::{Read, Write};
use std::os::unix::net::UnixStream;

struct Greetd(UnixStream);

impl Greetd {
    fn connect(path: &str) -> std::io::Result<Self> {
        UnixStream::connect(path).map(Greetd)
    }

    fn call(&mut self, msg: Value) -> std::io::Result<Value> {
        let data = msg.to_string().into_bytes();
        let mut out = (data.len() as u32).to_ne_bytes().to_vec();
        out.extend_from_slice(&data);
        self.0.write_all(&out)?;
        let mut len = [0u8; 4];
        self.0.read_exact(&mut len)?;
        let mut buf = vec![0u8; u32::from_ne_bytes(len) as usize];
        self.0.read_exact(&mut buf)?;
        serde_json::from_slice(&buf).map_err(std::io::Error::other)
    }
}

/// Ok: the session starts when we exit. Err: the text to show. Answers
/// every secret or visible prompt with the password.
pub fn login(user: &str, password: &str, cmd: &[String]) -> Result<(), String> {
    let Ok(sock) = std::env::var("GREETD_SOCK") else {
        return Err("sin greetd (modo de prueba)".into());
    };
    let io = |e: std::io::Error| e.to_string();
    let mut g = Greetd::connect(&sock).map_err(io)?;
    let mut reply = g.call(json!({"type": "create_session", "username": user})).map_err(io)?;
    while reply["type"] == "auth_message" {
        let kind = reply["auth_message_type"].as_str().unwrap_or("");
        let answer = if kind == "secret" || kind == "visible" { json!(password) } else { Value::Null };
        reply = g.call(json!({"type": "post_auth_message_response", "response": answer})).map_err(io)?;
    }
    if reply["type"] == "success" {
        reply = g.call(json!({"type": "start_session", "cmd": cmd, "env": []})).map_err(io)?;
        if reply["type"] == "success" {
            return Ok(());
        }
    }
    let _ = g.call(json!({"type": "cancel_session"}));
    if reply["error_type"] == "auth_error" {
        return Err("Contraseña incorrecta".into());
    }
    Err(reply["description"].as_str().filter(|s| !s.is_empty())
        .unwrap_or("Error al iniciar la sesión").to_string())
}
