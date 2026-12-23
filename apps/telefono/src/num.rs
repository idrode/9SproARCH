//! Phone numbers.

/// As the modem takes it: digits, * and #, a leading +.
pub fn dialable(n: &str) -> String {
    let n = n.trim();
    let digits: String = n.chars().filter(|c| c.is_ascii_digit() || matches!(c, '*' | '#')).collect();
    if n.starts_with('+') && !digits.is_empty() { format!("+{digits}") } else { digits }
}

/// What makes two numbers the same person: the last 9 digits (so with and
/// without the country's prefix), a short number whole, a name in letters
/// (SMS senders such as "Correos") as it is.
pub fn key(n: &str) -> String {
    if n.chars().any(char::is_alphabetic) {
        return n.trim().to_lowercase();
    }
    let d = dialable(n);
    let digits: String = d.chars().filter(char::is_ascii_digit).collect();
    if digits.len() == d.trim_start_matches('+').len() && digits.len() > 9 {
        digits[digits.len() - 9..].to_string()
    } else if digits.is_empty() {
        n.trim().to_string()
    } else {
        d.trim_start_matches('+').to_string()
    }
}

/// Seconds since 1970 of "2026-12-23T19:40:05+01", "...+01:00", "...Z" or
/// "....123456Z". None if it is anything else.
pub fn time(s: &str) -> Option<i64> {
    let n = |a: usize, b: usize| s.get(a..b)?.parse::<i64>().ok();
    let (y, m, d) = (n(0, 4)?, n(5, 7)?, n(8, 10)?);
    let (h, mi, sec) = (n(11, 13)?, n(14, 16)?, n(17, 19)?);
    if !(1..=12).contains(&m) || !(1..=31).contains(&d) {
        return None;
    }
    let zone = s[19..].trim_start_matches(|c: char| c == '.' || c.is_ascii_digit());
    let off = match zone.chars().next() {
        Some(c @ ('+' | '-')) => {
            let z: String = zone[1..].chars().filter(char::is_ascii_digit).collect();
            let hh: i64 = z.get(0..2)?.parse().ok()?;
            let mm: i64 = z.get(2..4).and_then(|v| v.parse().ok()).unwrap_or(0);
            (hh * 3600 + mm * 60) * if c == '-' { -1 } else { 1 }
        }
        _ => 0,
    };
    // days from the civil date (Howard Hinnant)
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let yoe = y - era * 400;
    let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + d - 1;
    let days = era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468;
    Some(days * 86400 + h * 3600 + mi * 60 + sec - off)
}

pub fn now() -> i64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs() as i64).unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn keys() {
        assert_eq!(key("+34 600 11 22 33"), key("600112233"));
        assert_eq!(key("+33612345678"), key("06 12 34 56 78"));
        assert_ne!(key("600112233"), key("600112234"));
        assert_eq!(key("Correos"), "correos");
        assert_eq!(key("22000"), "22000");
        assert_eq!(key("*#06#"), "*#06#");
        assert_eq!(dialable("+34 (600) 11-22"), "+346001122");
        assert_eq!(dialable("+"), "");
    }
    #[test]
    fn times() {
        assert_eq!(time("1970-01-02T00:00:00Z"), Some(86400));
        assert_eq!(time("2026-12-23T19:40:05+01"), Some(1798051205));
        assert_eq!(time("2026-12-23T18:40:05.123456Z"), Some(1798051205));
        assert_eq!(time("2026-12-23T19:40:05+01:00"), Some(1798051205));
        assert_eq!(time(""), None);
    }
}
