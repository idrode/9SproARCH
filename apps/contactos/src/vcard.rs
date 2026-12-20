//! Just enough vCard (4.0, as evolution-data-server keeps them) for the
//! address book: read the fields the app shows, and write them back into
//! the original card, so every other line (photos, UIDs, X- fields of other
//! programs) is kept as it was.

use serde::{Deserialize, Serialize};

use crate::photo::{self, Crop};

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct Phone {
    pub label: String,
    pub number: String,
}

/// A contact as the QML side sees it.
#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(default)]
pub struct Contact {
    pub uid: String,
    pub first: String,
    pub last: String,
    pub full: String,
    pub phones: Vec<Phone>,
    pub emails: Vec<String>,
    pub company: String,
    /// dd/mm/yyyy (or dd/mm), for editing
    pub bday: String,
    /// "14 de marzo de 1990", for showing
    pub birthday: String,
    pub address: String,
    pub notes: String,
    pub favorite: bool,
    /// what to show: a file:// URL, "" = initials
    pub photo: String,
    /// a new photo chosen in the form
    #[serde(rename = "photoNew")]
    pub photo_new: Option<Crop>,
    /// the photo taken away in the form
    #[serde(rename = "photoRemove")]
    pub photo_remove: bool,
}

/// One content line: NAME;PARAMS:VALUE (unfolded).
struct Line {
    name: String,
    params: String,
    value: String,
}

fn unfold(card: &str) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for raw in card.split('\n') {
        let raw = raw.strip_suffix('\r').unwrap_or(raw);
        if (raw.starts_with(' ') || raw.starts_with('\t')) && !out.is_empty() {
            out.last_mut().unwrap().push_str(&raw[1..]);
        } else if !raw.is_empty() {
            out.push(raw.to_string());
        }
    }
    out
}

fn parse_line(l: &str) -> Option<Line> {
    // the first ':' outside quotes ends the name and parameters
    let mut quoted = false;
    let mut colon = None;
    for (i, c) in l.char_indices() {
        match c {
            '"' => quoted = !quoted,
            ':' if !quoted => {
                colon = Some(i);
                break;
            }
            _ => {}
        }
    }
    let colon = colon?;
    let head = &l[..colon];
    let (name, params) = match head.find(';') {
        Some(i) => (&head[..i], &head[i + 1..]),
        None => (head, ""),
    };
    // "item1.TEL" (Apple's groups): keep only the name
    let name = name.rsplit('.').next().unwrap_or(name);
    Some(Line { name: name.to_ascii_uppercase(), params: params.to_string(), value: l[colon + 1..].to_string() })
}

fn unescape(s: &str) -> String {
    let mut out = String::new();
    let mut it = s.chars();
    while let Some(c) = it.next() {
        if c == '\\' {
            match it.next() {
                Some('n') | Some('N') => out.push('\n'),
                Some(o) => out.push(o),
                None => {}
            }
        } else {
            out.push(c);
        }
    }
    out
}

fn escape(s: &str) -> String {
    s.replace('\\', "\\\\").replace('\n', "\\n").replace(',', "\\,").replace(';', "\\;")
}

/// Split a structured value on unescaped ';'.
fn components(v: &str) -> Vec<String> {
    let mut out = vec![String::new()];
    let mut esc = false;
    for c in v.chars() {
        if esc {
            out.last_mut().unwrap().push('\\');
            out.last_mut().unwrap().push(c);
            esc = false;
        } else if c == '\\' {
            esc = true;
        } else if c == ';' {
            out.push(String::new());
        } else {
            out.last_mut().unwrap().push(c);
        }
    }
    out.into_iter().map(|c| unescape(&c)).collect()
}

fn tel_label(params: &str) -> String {
    let p = params.to_ascii_lowercase();
    if p.contains("cell") {
        "Móvil".into()
    } else if p.contains("home") {
        "Casa".into()
    } else if p.contains("work") {
        "Trabajo".into()
    } else {
        "Otro".into()
    }
}

fn tel_type(label: &str) -> &'static str {
    match label {
        "Móvil" => "cell",
        "Casa" => "home",
        "Trabajo" => "work",
        _ => "voice",
    }
}

const MONTHS: [&str; 12] = [
    "enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre",
    "diciembre",
];

/// BDAY (19900314, 1990-03-14, --0314) -> (dd/mm/yyyy, "14 de marzo de 1990")
fn bday_from_vcard(v: &str) -> (String, String) {
    let digits: String = v.chars().filter(|c| c.is_ascii_digit()).collect();
    let (y, m, d) = if v.starts_with("--") && digits.len() >= 4 {
        (None, &digits[0..2], &digits[2..4])
    } else if digits.len() >= 8 {
        (Some(&digits[0..4]), &digits[4..6], &digits[6..8])
    } else {
        return (String::new(), String::new());
    };
    let mi: usize = m.parse().unwrap_or(0);
    let di: u32 = d.parse().unwrap_or(0);
    if !(1..=12).contains(&mi) || di == 0 {
        return (String::new(), String::new());
    }
    let month = MONTHS[mi - 1];
    match y {
        Some(y) => (format!("{d}/{m}/{y}"), format!("{di} de {month} de {y}")),
        None => (format!("{d}/{m}"), format!("{di} de {month}")),
    }
}

/// dd/mm/yyyy or dd/mm -> BDAY value
fn bday_to_vcard(s: &str) -> Option<String> {
    let parts: Vec<&str> = s.split(|c| c == '/' || c == '-' || c == '.' || c == ' ').filter(|p| !p.is_empty()).collect();
    let num = |p: &str| p.parse::<u32>().ok();
    match parts.as_slice() {
        [d, m, y] => {
            let (d, m, y) = (num(d)?, num(m)?, num(y)?);
            if !(1..=31).contains(&d) || !(1..=12).contains(&m) || y < 1000 {
                return None;
            }
            Some(format!("{y:04}{m:02}{d:02}"))
        }
        [d, m] => {
            let (d, m) = (num(d)?, num(m)?);
            if !(1..=31).contains(&d) || !(1..=12).contains(&m) {
                return None;
            }
            Some(format!("--{m:02}{d:02}"))
        }
        _ => None,
    }
}

pub fn parse(card: &str) -> Contact {
    let mut c = Contact::default();
    for l in unfold(card).iter().filter_map(|l| parse_line(l)) {
        match l.name.as_str() {
            "UID" => c.uid = unescape(&l.value),
            "FN" => c.full = unescape(&l.value),
            "N" => {
                let n = components(&l.value);
                c.last = n.first().cloned().unwrap_or_default();
                c.first = n.get(1).cloned().unwrap_or_default();
            }
            "TEL" => {
                let number = unescape(l.value.strip_prefix("tel:").unwrap_or(&l.value));
                if !number.trim().is_empty() {
                    c.phones.push(Phone { label: tel_label(&l.params), number });
                }
            }
            "EMAIL" => {
                let e = unescape(&l.value);
                if !e.trim().is_empty() {
                    c.emails.push(e);
                }
            }
            "ORG" => c.company = components(&l.value).into_iter().next().unwrap_or_default(),
            "BDAY" => (c.bday, c.birthday) = bday_from_vcard(&l.value),
            "ADR" => {
                c.address = components(&l.value)
                    .into_iter()
                    .filter(|p| !p.trim().is_empty())
                    .collect::<Vec<_>>()
                    .join(", ")
            }
            "NOTE" => c.notes = unescape(&l.value),
            "X-FOLKS-FAVOURITE" => c.favorite = l.value.trim().eq_ignore_ascii_case("true"),
            "PHOTO" if c.photo.is_empty() => c.photo = photo::display(&l.params, &l.value, &c.uid),
            _ => {}
        }
    }
    if c.first.is_empty() && c.last.is_empty() {
        c.first = c.full.clone();
    }
    if c.full.is_empty() {
        c.full = format!("{} {}", c.first, c.last).trim().to_string();
    }
    c
}

/// The lines this app writes: replaced as a whole on save.
const OURS: [&str; 11] =
    ["FN", "N", "X-EVOLUTION-FILE-AS", "TEL", "EMAIL", "ORG", "BDAY", "ADR", "NOTE", "X-FOLKS-FAVOURITE", "REV"];

/// A long line folded at 75 octets, as vCard wants (continuations start
/// with a space).
fn fold(line: &str) -> String {
    if line.len() <= 75 {
        return line.to_string();
    }
    let mut out = String::new();
    let mut n = 0;
    for ch in line.chars() {
        let l = ch.len_utf8();
        if n + l > 74 {
            out.push_str("\r\n ");
            n = 1;
        }
        out.push(ch);
        n += l;
    }
    out
}

/// The contact written into its original card (or a new one). `new_photo`:
/// the PHOTO value of a photo chosen now (from photo::make).
pub fn write(c: &Contact, original: Option<&str>, new_photo: Option<&str>) -> String {
    let drop_photo = new_photo.is_some() || c.photo_remove;
    let mut keep: Vec<String> = Vec::new();
    if let Some(orig) = original {
        for l in unfold(orig) {
            let name = parse_line(&l).map(|p| p.name).unwrap_or_default();
            if name == "BEGIN" || name == "END" || name == "VERSION" || OURS.contains(&name.as_str())
                || (drop_photo && name == "PHOTO")
            {
                continue;
            }
            keep.push(l);
        }
    } else if !c.uid.is_empty() {
        keep.push(format!("UID:{}", escape(&c.uid)));
    }
    let first = c.first.trim();
    let last = c.last.trim();
    let full = format!("{first} {last}").trim().to_string();
    let mut out = vec!["BEGIN:VCARD".to_string(), "VERSION:4.0".to_string()];
    out.extend(keep);
    out.push(format!("FN:{}", escape(&full)));
    out.push(format!("N:{};{};;;", escape(last), escape(first)));
    out.push(format!("X-EVOLUTION-FILE-AS:{}", escape(&full)));
    for p in &c.phones {
        if !p.number.trim().is_empty() {
            out.push(format!("TEL;TYPE={}:{}", tel_type(&p.label), escape(p.number.trim())));
        }
    }
    for e in &c.emails {
        if !e.trim().is_empty() {
            out.push(format!("EMAIL:{}", escape(e.trim())));
        }
    }
    if !c.company.trim().is_empty() {
        out.push(format!("ORG:{}", escape(c.company.trim())));
    }
    if let Some(b) = bday_to_vcard(&c.bday) {
        out.push(format!("BDAY:{b}"));
    }
    if !c.address.trim().is_empty() {
        out.push(format!("ADR:;;{};;;;", escape(c.address.trim())));
    }
    if !c.notes.trim().is_empty() {
        out.push(format!("NOTE:{}", escape(c.notes.trim())));
    }
    if c.favorite {
        out.push("X-FOLKS-FAVOURITE:true".into());
    }
    if let Some(p) = new_photo {
        out.push(fold(&format!("PHOTO:{p}")));
    }
    out.push("END:VCARD".into());
    out.join("\r\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    const CARD: &str = "BEGIN:VCARD\r\nVERSION:4.0\r\nUID:abc\r\nN:Gil;Ana;;;\r\nFN:Ana Gil\r\nX-EVOLUTION-FILE-AS:Gil\\, Ana\r\nTEL;X-EVOLUTION-E164=600000000,\"+34\";TYPE=cell,CELL:+34 600 00 00 00\r\nPHOTO;VALUE=uri:file:///x.jpg\r\nNOTE:una\\ndos\\; tres\r\nBDAY:19900314\r\nEND:VCARD";

    #[test]
    fn reads() {
        let c = parse(CARD);
        assert_eq!(c.uid, "abc");
        assert_eq!(c.first, "Ana");
        assert_eq!(c.last, "Gil");
        assert_eq!(c.phones.len(), 1);
        assert_eq!(c.phones[0].label, "Móvil");
        assert_eq!(c.phones[0].number, "+34 600 00 00 00");
        assert_eq!(c.notes, "una\ndos; tres");
        assert_eq!(c.bday, "14/03/1990");
        assert_eq!(c.birthday, "14 de marzo de 1990");
    }

    #[test]
    fn round_trip_keeps_other_lines() {
        let mut c = parse(CARD);
        c.first = "Ana María".into();
        c.favorite = true;
        let w = write(&c, Some(CARD), None);
        assert!(w.contains("PHOTO;VALUE=uri:file:///x.jpg"));
        assert!(w.contains("UID:abc"));
        assert!(w.contains("N:Gil;Ana María;;;"));
        assert!(w.contains("X-FOLKS-FAVOURITE:true"));
        assert_eq!(w.matches("BEGIN:VCARD").count(), 1);
        assert!(w.contains("PHOTO;VALUE=uri:file:///x.jpg"));
        let again = parse(&w);
        assert_eq!(again.photo, "file:///x.jpg");
        assert_eq!(again.first, "Ana María");
        assert_eq!(again.notes, "una\ndos; tres");
        assert_eq!(again.bday, "14/03/1990");
        assert!(again.favorite);
    }

    #[test]
    fn new_photo_replaces_old() {
        let c = parse(CARD);
        let w = write(&c, Some(CARD), Some("data:image/jpeg;base64,QUJD"));
        assert!(!w.contains("file:///x.jpg"));
        assert!(w.contains("PHOTO:data:image/jpeg;base64,QUJD"));
        let mut r = parse(CARD);
        r.photo_remove = true;
        assert!(!write(&r, Some(CARD), None).contains("PHOTO"));
        let long = fold(&format!("PHOTO:{}", "A".repeat(200)));
        assert!(long.split("\r\n").all(|l| l.len() <= 75));
        assert_eq!(unfold(&long).concat(), format!("PHOTO:{}", "A".repeat(200)));
    }

    #[test]
    fn birthdays() {
        assert_eq!(bday_to_vcard("14/3/1990").as_deref(), Some("19900314"));
        assert_eq!(bday_to_vcard("14/03").as_deref(), Some("--0314"));
        assert_eq!(bday_to_vcard("marzo"), None);
        assert_eq!(bday_from_vcard("--0314").1, "14 de marzo");
    }
}
