//! The little of protobuf that the push channel needs.

#[derive(Default)]
pub struct Out(pub Vec<u8>);

pub fn varint(out: &mut Vec<u8>, mut v: u64) {
    while v > 0x7f {
        out.push(v as u8 | 0x80);
        v >>= 7;
    }
    out.push(v as u8);
}

impl Out {
    pub fn int(mut self, field: u32, v: u64) -> Self {
        varint(&mut self.0, u64::from(field) << 3);
        varint(&mut self.0, v);
        self
    }
    pub fn fixed(mut self, field: u32, v: u64) -> Self {
        varint(&mut self.0, u64::from(field) << 3 | 1);
        self.0.extend(v.to_le_bytes());
        self
    }
    pub fn bytes(mut self, field: u32, v: impl AsRef<[u8]>) -> Self {
        varint(&mut self.0, u64::from(field) << 3 | 2);
        varint(&mut self.0, v.as_ref().len() as u64);
        self.0.extend(v.as_ref());
        self
    }
}

/// A varint at the start of `b` and its length; None if it is not whole yet.
pub fn read_varint(b: &[u8]) -> Option<(u64, usize)> {
    let mut v = 0u64;
    for (i, x) in b.iter().enumerate().take(10) {
        v |= u64::from(x & 0x7f) << (7 * i as u32).min(63);
        if x & 0x80 == 0 {
            return Some((v, i + 1));
        }
    }
    None
}

pub enum Val<'a> {
    Int(u64),
    Bytes(&'a [u8]),
}
impl Val<'_> {
    pub fn int(&self) -> u64 {
        if let Val::Int(v) = self { *v } else { 0 }
    }
    pub fn text(&self) -> String {
        if let Val::Bytes(b) = self { String::from_utf8_lossy(b).into_owned() } else { String::new() }
    }
}

/// The fields of a message, in order. Stops at the first thing it does not know.
pub fn fields(mut b: &[u8]) -> Vec<(u32, Val<'_>)> {
    let mut all = Vec::new();
    while let Some((key, n)) = read_varint(b) {
        b = &b[n..];
        let val = match key & 7 {
            0 => {
                let Some((v, n)) = read_varint(b) else { break };
                b = &b[n..];
                Val::Int(v)
            }
            1 => {
                let Some(x) = b.first_chunk::<8>() else { break };
                b = &b[8..];
                Val::Int(u64::from_le_bytes(*x))
            }
            2 => {
                let Some((len, n)) = read_varint(b) else { break };
                let Some(x) = usize::try_from(len).ok().and_then(|l| b[n..].get(..l)) else { break };
                b = &b[n + x.len()..];
                Val::Bytes(x)
            }
            5 => {
                let Some(x) = b.first_chunk::<4>() else { break };
                b = &b[4..];
                Val::Int(u32::from_le_bytes(*x).into())
            }
            _ => break,
        };
        all.push(((key >> 3) as u32, val));
    }
    all
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn what_is_written_is_read() {
        let m = Out::default().int(1, 300).bytes(7, "hola").fixed(13, u64::MAX - 1).0;
        let f = fields(&m);
        assert_eq!((f[0].0, f[0].1.int()), (1, 300));
        assert_eq!((f[1].0, f[1].1.text()), (7, "hola".to_string()));
        assert_eq!((f[2].0, f[2].1.int()), (13, u64::MAX - 1));
    }
    #[test]
    fn a_cut_message_does_not_panic() {
        let m = Out::default().int(1, 300).bytes(7, "hola").fixed(13, 9).0;
        for n in 0..m.len() { fields(&m[..n]); }
        assert!(read_varint(&[0x80, 0x80]).is_none());
        fields(&[0x0a, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01]);
    }
}
