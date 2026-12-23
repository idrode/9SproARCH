//! The history: calls and messages, in ~/.local/share/nx769j-telefono/
//! telefono.db (only the user can read it). Only the service opens it.

use rusqlite::{params, Connection, OpenFlags, OptionalExtension};
use serde_json::{json, Value};
use std::os::unix::fs::{DirBuilderExt, PermissionsExt};
use std::path::PathBuf;

use crate::num;

pub type Res<T> = Result<T, Box<dyn std::error::Error>>;

pub const SENDING: i64 = 1;
pub const SENT: i64 = 2;
pub const FAILED: i64 = 3;

pub struct Db(Connection);

fn home() -> PathBuf {
    PathBuf::from(std::env::var("HOME").unwrap_or_default())
}

impl Db {
    pub fn open() -> Res<Db> {
        let dir = match std::env::var("NX769J_TELEFONO_DIR") {
            Ok(d) => PathBuf::from(d), // tests
            Err(_) => home().join(".local/share/nx769j-telefono"),
        };
        std::fs::DirBuilder::new().recursive(true).mode(0o700).create(&dir)?;
        let file = dir.join("telefono.db");
        let c = Connection::open(&file)?;
        std::fs::set_permissions(&file, std::fs::Permissions::from_mode(0o600))?;
        Db::setup(c)
    }

    fn setup(c: Connection) -> Res<Db> {
        c.busy_timeout(std::time::Duration::from_secs(5))?;
        c.execute_batch(
            "PRAGMA secure_delete = ON;
             CREATE TABLE IF NOT EXISTS calls (
                id INTEGER PRIMARY KEY, number TEXT NOT NULL, incoming INTEGER NOT NULL,
                start INTEGER NOT NULL, answered INTEGER, end INTEGER,
                rejected INTEGER NOT NULL DEFAULT 0, seen INTEGER NOT NULL DEFAULT 1,
                UNIQUE (number, start, incoming));
             CREATE TABLE IF NOT EXISTS messages (
                id INTEGER PRIMARY KEY, thread TEXT NOT NULL, number TEXT NOT NULL,
                text TEXT NOT NULL, incoming INTEGER NOT NULL, time INTEGER NOT NULL,
                status INTEGER NOT NULL DEFAULT 0, seen INTEGER NOT NULL DEFAULT 1);
             CREATE INDEX IF NOT EXISTS by_thread ON messages (thread, time);",
        )?;
        Ok(Db(c))
    }

    /// What a stop in the middle left half done.
    pub fn tidy(&self) -> Res<()> {
        self.0.execute("UPDATE messages SET status = ?1 WHERE status = ?2", [FAILED, SENDING])?;
        self.0.execute("UPDATE calls SET end = COALESCE(answered, start) WHERE end IS NULL", [])?;
        Ok(())
    }

    // ── calls ──
    pub fn call_new(&self, number: &str, incoming: bool, start: i64) -> Res<i64> {
        self.0.execute(
            "INSERT OR IGNORE INTO calls (number, incoming, start) VALUES (?1, ?2, ?3)",
            params![number, incoming, start],
        )?;
        Ok(self.0.query_row(
            "SELECT id FROM calls WHERE number = ?1 AND incoming = ?2 AND start = ?3",
            params![number, incoming, start],
            |r| r.get(0),
        )?)
    }
    pub fn call_answered(&self, id: i64, t: i64) -> Res<()> {
        self.0.execute("UPDATE calls SET answered = ?2 WHERE id = ?1", [id, t])?;
        Ok(())
    }
    pub fn call_end(&self, id: i64, t: i64, rejected: bool, seen: bool) -> Res<()> {
        self.0.execute(
            "UPDATE calls SET end = ?2, rejected = ?3, seen = ?4 WHERE id = ?1",
            params![id, t, rejected, seen],
        )?;
        Ok(())
    }
    pub fn calls(&self) -> Res<Vec<Value>> {
        let mut st = self.0.prepare(
            "SELECT id, number, incoming, start, answered, end, rejected, seen FROM calls ORDER BY start DESC, id DESC LIMIT 500",
        )?;
        let rows = st.query_map([], |r| {
            Ok(json!({
                "id": r.get::<_, i64>(0)?, "number": r.get::<_, String>(1)?,
                "incoming": r.get::<_, bool>(2)?, "start": r.get::<_, i64>(3)?,
                "answered": r.get::<_, Option<i64>>(4)?, "end": r.get::<_, Option<i64>>(5)?,
                "rejected": r.get::<_, bool>(6)?, "seen": r.get::<_, bool>(7)?,
            }))
        })?;
        Ok(rows.collect::<Result<_, _>>()?)
    }
    /// One call, or all of them (id 0).
    pub fn call_delete(&self, id: i64) -> Res<()> {
        self.0.execute("DELETE FROM calls WHERE (id = ?1 OR ?1 = 0) AND end IS NOT NULL", [id])?;
        Ok(())
    }
    pub fn calls_seen(&self) -> Res<bool> {
        Ok(self.0.execute("UPDATE calls SET seen = 1 WHERE seen = 0", [])? > 0)
    }

    // ── messages ──
    /// Stores an SMS; None if it was already there (read twice from the modem).
    pub fn received(&self, number: &str, text: &str, time: i64) -> Res<Option<i64>> {
        self.add(number, text, true, time, 0, false)
    }
    pub fn outgoing(&self, number: &str, text: &str, time: i64) -> Res<i64> {
        self.0.execute(
            "INSERT INTO messages (thread, number, text, incoming, time, status, seen) VALUES (?1, ?2, ?3, 0, ?4, ?5, 1)",
            params![num::key(number), number, text, time, SENDING],
        )?;
        Ok(self.0.last_insert_rowid())
    }
    fn add(&self, number: &str, text: &str, incoming: bool, time: i64, status: i64, seen: bool) -> Res<Option<i64>> {
        let key = num::key(number);
        let there: Option<i64> = self.0.query_row(
            "SELECT id FROM messages WHERE thread = ?1 AND time = ?2 AND text = ?3 AND incoming = ?4",
            params![key, time, text, incoming],
            |r| r.get(0),
        ).optional()?;
        if there.is_some() {
            return Ok(None);
        }
        self.0.execute(
            "INSERT INTO messages (thread, number, text, incoming, time, status, seen) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
            params![key, number, text, incoming, time, status, seen],
        )?;
        Ok(Some(self.0.last_insert_rowid()))
    }
    pub fn status(&self, id: i64, status: i64) -> Res<()> {
        self.0.execute("UPDATE messages SET status = ?2 WHERE id = ?1", [id, status])?;
        Ok(())
    }
    /// A failed message, to send it again: (number, text).
    pub fn failed(&self, id: i64) -> Res<Option<(String, String)>> {
        Ok(self.0.query_row(
            "SELECT number, text FROM messages WHERE id = ?1 AND status = ?2",
            [id, FAILED],
            |r| Ok((r.get(0)?, r.get(1)?)),
        ).optional()?)
    }
    pub fn threads(&self) -> Res<Vec<Value>> {
        let mut st = self.0.prepare(
            "SELECT m.thread, m.number, m.text, m.incoming, m.time, m.status,
                    (SELECT COUNT(*) FROM messages u WHERE u.thread = m.thread AND u.seen = 0)
             FROM messages m
             WHERE m.id = (SELECT id FROM messages x WHERE x.thread = m.thread ORDER BY time DESC, id DESC LIMIT 1)
             ORDER BY m.time DESC, m.id DESC",
        )?;
        let rows = st.query_map([], |r| {
            Ok(json!({
                "thread": r.get::<_, String>(0)?, "number": r.get::<_, String>(1)?,
                "text": r.get::<_, String>(2)?, "incoming": r.get::<_, bool>(3)?,
                "time": r.get::<_, i64>(4)?, "status": r.get::<_, i64>(5)?, "unread": r.get::<_, i64>(6)?,
            }))
        })?;
        Ok(rows.collect::<Result<_, _>>()?)
    }
    /// The last 1000 of a conversation, oldest first.
    pub fn messages(&self, thread: &str) -> Res<Vec<Value>> {
        let mut st = self.0.prepare(
            "SELECT id, text, incoming, time, status FROM messages WHERE thread = ?1 ORDER BY time DESC, id DESC LIMIT 1000",
        )?;
        let rows = st.query_map([thread], |r| {
            Ok(json!({
                "id": r.get::<_, i64>(0)?, "text": r.get::<_, String>(1)?, "incoming": r.get::<_, bool>(2)?,
                "time": r.get::<_, i64>(3)?, "status": r.get::<_, i64>(4)?,
            }))
        })?;
        let mut v = rows.collect::<Result<Vec<_>, _>>()?;
        v.reverse();
        Ok(v)
    }
    pub fn read(&self, thread: &str) -> Res<bool> {
        Ok(self.0.execute("UPDATE messages SET seen = 1 WHERE thread = ?1 AND seen = 0", [thread])? > 0)
    }
    pub fn message_delete(&self, id: i64) -> Res<()> {
        self.0.execute("DELETE FROM messages WHERE id = ?1", [id])?;
        Ok(())
    }
    pub fn thread_delete(&self, thread: &str) -> Res<()> {
        self.0.execute("DELETE FROM messages WHERE thread = ?1", [thread])?;
        Ok(())
    }

    // ── the history of GNOME Calls and Chatty (read only; twice is harmless) ──
    pub fn import(&self) -> Res<(usize, usize)> {
        let ro = |p: PathBuf| {
            p.exists().then(|| Connection::open_with_flags(p, OpenFlags::SQLITE_OPEN_READ_ONLY)).transpose()
        };
        let (mut nc, mut nm) = (0, 0);
        if let Some(c) = ro(home().join(".local/share/calls/records.db"))? {
            let mut st = c.prepare("SELECT target, inbound, start, answered, end FROM calls WHERE protocol = 'tel'")?;
            let mut rows = st.query([])?;
            while let Some(r) = rows.next()? {
                let t = |i: usize| -> Option<i64> { num::time(&r.get::<_, Option<String>>(i).ok()??) };
                let Some(start) = t(2) else { continue };
                let number: String = r.get(0)?;
                nc += self.0.execute(
                    "INSERT OR IGNORE INTO calls (number, incoming, start, answered, end) VALUES (?1, ?2, ?3, ?4, ?5)",
                    params![number, r.get::<_, bool>(1)?, start, t(3), t(4).unwrap_or(start)],
                )?;
            }
        }
        if let Some(c) = ro(home().join(".purple/chatty/db/chatty-history.db"))? {
            // protocol 1 = SMS over ModemManager, type 0 = one person; direction 1 in, -1 out
            let mut st = c.prepare(
                "SELECT t.name, m.body, m.direction, m.time FROM messages m
                 JOIN threads t ON t.id = m.thread_id JOIN accounts a ON a.id = t.account_id
                 WHERE a.protocol = 1 AND t.type = 0 AND m.direction IN (1, -1) ORDER BY m.time, m.id",
            )?;
            let mut rows = st.query([])?;
            while let Some(r) = rows.next()? {
                let (number, text): (String, String) = (r.get(0)?, r.get(1)?);
                let incoming = r.get::<_, i64>(2)? == 1;
                let status = if incoming { 0 } else { SENT };
                nm += self.add(&number, &text, incoming, r.get(3)?, status, true)?.is_some() as usize;
            }
        }
        Ok((nc, nm))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn history() -> Res<()> {
        let d = Db::setup(Connection::open_in_memory()?)?;
        assert!(d.received("+34600112233", "hola", 100)?.is_some());
        assert!(d.received("+34600112233", "hola", 100)?.is_none());
        let id = d.outgoing("600112233", "qué tal", 200)?;
        let t = d.threads()?;
        assert_eq!(t.len(), 1); // with and without the prefix: one conversation
        assert_eq!((t[0]["unread"].as_i64(), t[0]["text"].as_str()), (Some(1), Some("qué tal")));
        d.tidy()?;
        assert_eq!(d.failed(id)?.unwrap().1, "qué tal");
        assert!(d.read("600112233")?);
        assert_eq!(d.messages("600112233")?.len(), 2);
        d.thread_delete("600112233")?;
        assert!(d.threads()?.is_empty());

        let c = d.call_new("22000", true, 10)?;
        d.call_delete(0)?; // one in progress stays
        assert_eq!(d.calls()?.len(), 1);
        d.call_end(c, 20, false, false)?;
        assert!(d.calls_seen()?);
        d.call_delete(0)?;
        assert!(d.calls()?.is_empty());
        Ok(())
    }
}
