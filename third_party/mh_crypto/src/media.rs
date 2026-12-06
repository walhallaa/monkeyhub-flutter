//! Chunked AEAD for media (section 12): AES-256-GCM, 64 KiB segments, STREAM construction.
//!
//! Blob layout: header(8) = version(1) | noncePrefix(7), then n segments, each
//! ciphertext(segLen) | tag(16). Segment nonce (12 bytes) = noncePrefix(7) | segIndex u32 BE (4) |
//! lastFlag(1). The plaintext is zero-padded to padme(plainLen) before segmentation, so the stored
//! size reveals at most ~12% of the length; the true length travels inside the message ct.
//! The key is random per file (never derived from content: no convergent encryption).
//! Segment i can be decrypted alone (range requests); truncation is detected via the last flag.

use crate::util::*;
use aes_gcm::aead::{AeadInOut, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use sha2::{Digest, Sha256};

pub const SEGMENT: usize = 64 * 1024;
pub const TAG: usize = 16;
pub const HEADER: usize = 8;
const AAD: &[u8] = b"mh-media-v1";

#[derive(Clone, Debug)]
pub struct MediaLayout {
    pub plain_len: u64,
    pub padded_len: u64,
    pub segments: u64,
    pub cipher_len: u64,
    pub header_len: u32,
    /// Ciphertext bytes of a full segment (SEGMENT + TAG).
    pub full_segment_cipher_len: u32,
}

pub fn media_layout(plain_len: u64) -> MediaLayout {
    let padded = padme(plain_len);
    let segments = if padded == 0 { 1 } else { padded.div_ceil(SEGMENT as u64) };
    MediaLayout {
        plain_len,
        padded_len: padded,
        segments,
        cipher_len: HEADER as u64 + padded + TAG as u64 * segments,
        header_len: HEADER as u32,
        full_segment_cipher_len: (SEGMENT + TAG) as u32,
    }
}

fn seg_plain_len(l: &MediaLayout, i: u64) -> u64 {
    if i + 1 < l.segments {
        SEGMENT as u64
    } else {
        l.padded_len - SEGMENT as u64 * (l.segments - 1)
    }
}

/// Byte range [start, end) of segment `index` inside the blob (for HTTP Range).
pub fn media_segment_range(plain_len: u64, index: u64) -> Res<(u64, u64)> {
    let l = media_layout(plain_len);
    if index >= l.segments {
        return Err("media: segment index out of range".into());
    }
    let start = HEADER as u64 + index * (SEGMENT + TAG) as u64;
    Ok((start, start + seg_plain_len(&l, index) + TAG as u64))
}

/// For a plaintext byte range [from, to): (first segment, last segment inclusive).
pub fn media_segments_for_plain_range(plain_len: u64, from: u64, to: u64) -> Res<(u64, u64)> {
    if from >= to || to > plain_len {
        return Err("media: bad plaintext range".into());
    }
    Ok((from / SEGMENT as u64, (to - 1) / SEGMENT as u64))
}

fn nonce(prefix: &[u8], idx: u32, last: bool) -> [u8; 12] {
    let mut n = [0u8; 12];
    n[..7].copy_from_slice(prefix);
    n[7..11].copy_from_slice(&idx.to_be_bytes());
    n[11] = last as u8;
    n
}

/// Encrypt `pt` into `out` (appends ciphertext | tag) without intermediate allocations.
fn seal_seg_into(c: &Aes256Gcm, prefix: &[u8], idx: u64, last: bool, pt: &[u8], out: &mut Vec<u8>) -> Res<()> {
    let n = nonce(prefix, u32::try_from(idx).map_err(|_| "media: too many segments".to_string())?, last);
    let start = out.len();
    out.extend_from_slice(pt);
    let tag = c
        .encrypt_inout_detached(&Nonce::from(n), AAD, (&mut out[start..]).into())
        .map_err(|_| "media: seal failed".to_string())?;
    out.extend_from_slice(&tag);
    Ok(())
}

pub fn media_generate_key() -> Vec<u8> {
    rand_vec(32)
}

#[derive(Clone, Debug)]
pub struct MediaInfo {
    pub plain_len: u64,
    pub padded_len: u64,
    pub cipher_len: u64,
    /// SHA-256 of the entire stored blob (header + segments); goes inside the message ct.
    pub cipher_sha256: Vec<u8>,
}

/// Streaming encryptor. `push` returns ciphertext bytes ready to upload; `finish` flushes the rest.
pub struct MediaEncryptor {
    cipher: Aes256Gcm,
    prefix: [u8; 7],
    layout: MediaLayout,
    idx: u64,
    buf: Vec<u8>,
    fed: u64,
    hasher: Sha256,
    header_sent: bool,
}

impl MediaEncryptor {
    pub fn new(key: Vec<u8>, plain_len: u64) -> Res<MediaEncryptor> {
        let cipher = Aes256Gcm::new_from_slice(&key).map_err(|_| "media: key must be 32 bytes".to_string())?;
        Ok(MediaEncryptor {
            cipher,
            prefix: rand_bytes::<7>(),
            layout: media_layout(plain_len),
            idx: 0,
            buf: Vec::new(),
            fed: 0,
            hasher: Sha256::new(),
            header_sent: false,
        })
    }

    fn header_into(&mut self, out: &mut Vec<u8>) {
        if !self.header_sent {
            out.push(1u8);
            out.extend_from_slice(&self.prefix);
            self.header_sent = true;
        }
    }

    fn seal_next(&mut self, pt: &[u8], out: &mut Vec<u8>) -> Res<()> {
        let last = self.idx + 1 == self.layout.segments;
        seal_seg_into(&self.cipher, &self.prefix, self.idx, last, pt, out)?;
        self.idx += 1;
        Ok(())
    }

    /// Seals every complete segment available; `buf` only ever holds a partial segment.
    fn feed(&mut self, mut data: &[u8], out: &mut Vec<u8>) -> Res<()> {
        self.header_into(out);
        // top up a partially filled segment first
        if !self.buf.is_empty() && self.idx < self.layout.segments {
            let want = seg_plain_len(&self.layout, self.idx) as usize;
            let take = (want - self.buf.len()).min(data.len());
            self.buf.extend_from_slice(&data[..take]);
            data = &data[take..];
            if self.buf.len() == want {
                let seg = std::mem::take(&mut self.buf);
                self.seal_next(&seg, out)?;
                self.buf = seg;
                self.buf.clear();
            }
        }
        // full segments straight from the caller's slice
        while self.idx < self.layout.segments {
            let want = seg_plain_len(&self.layout, self.idx) as usize;
            if data.len() < want {
                break;
            }
            self.seal_next(&data[..want], out)?;
            data = &data[want..];
        }
        self.buf.extend_from_slice(data);
        Ok(())
    }

    pub fn push(&mut self, chunk: Vec<u8>) -> Res<Vec<u8>> {
        self.fed += chunk.len() as u64;
        if self.fed > self.layout.plain_len {
            return Err("media: more bytes than declared plain_len".into());
        }
        let mut out = Vec::with_capacity(chunk.len() + chunk.len() / SEGMENT * TAG + HEADER + TAG + SEGMENT);
        self.feed(&chunk, &mut out)?;
        self.hasher.update(&out);
        Ok(out)
    }

    /// Returns the final ciphertext bytes and the blob info.
    pub fn finish(&mut self) -> Res<(Vec<u8>, MediaInfo)> {
        if self.fed != self.layout.plain_len {
            return Err("media: fewer bytes than declared plain_len".into());
        }
        let mut out = Vec::new();
        self.header_into(&mut out);
        // final (possibly empty) segment: zero-pad to its Padmé length
        while self.idx < self.layout.segments {
            let want = seg_plain_len(&self.layout, self.idx) as usize;
            let mut seg = std::mem::take(&mut self.buf);
            seg.resize(want, 0);
            self.seal_next(&seg, &mut out)?;
        }
        self.hasher.update(&out);
        let digest = self.hasher.clone().finalize().to_vec();
        Ok((
            out,
            MediaInfo {
                plain_len: self.layout.plain_len,
                padded_len: self.layout.padded_len,
                cipher_len: self.layout.cipher_len,
                cipher_sha256: digest,
            },
        ))
    }
}

/// One-shot encrypt (small files, tests). Returns (blob, info).
pub fn media_encrypt(key: Vec<u8>, plaintext: Vec<u8>) -> Res<(Vec<u8>, MediaInfo)> {
    let mut e = MediaEncryptor::new(key, plaintext.len() as u64)?;
    let mut out = e.push(plaintext)?;
    let (tail, info) = e.finish()?;
    out.extend_from_slice(&tail);
    Ok((out, info))
}

/// Decrypt one segment independently. `header` is the first 8 bytes of the blob. The returned
/// bytes still include Padmé zeros for the final segment; truncate to plain_len at the caller
/// (media_decrypt_segment_trimmed does it).
pub fn media_decrypt_segment(key: Vec<u8>, header: Vec<u8>, index: u64, is_last: bool, segment_ct: Vec<u8>) -> Res<Vec<u8>> {
    if header.len() < HEADER || header[0] != 1 {
        return Err("media: bad header".into());
    }
    let c = Aes256Gcm::new_from_slice(&key).map_err(|_| "media: key must be 32 bytes".to_string())?;
    open_seg(&c, &header[1..8], index, is_last, &segment_ct)
}

fn open_seg(c: &Aes256Gcm, prefix: &[u8], index: u64, is_last: bool, segment_ct: &[u8]) -> Res<Vec<u8>> {
    let mut buf = Vec::with_capacity(segment_ct.len());
    open_seg_into(c, prefix, index, is_last, segment_ct, &mut buf)?;
    Ok(buf)
}

/// Decrypts `segment_ct` and appends the plaintext to `out` (rolled back on failure).
fn open_seg_into(c: &Aes256Gcm, prefix: &[u8], index: u64, is_last: bool, segment_ct: &[u8], out: &mut Vec<u8>) -> Res<()> {
    if segment_ct.len() < TAG {
        return Err("media: segment authentication failed".into());
    }
    let n = nonce(prefix, u32::try_from(index).map_err(|_| "media: index".to_string())?, is_last);
    let (body, tag) = segment_ct.split_at(segment_ct.len() - TAG);
    let start = out.len();
    out.extend_from_slice(body);
    let tag = aes_gcm::Tag::try_from(tag).map_err(|_| "media: bad tag".to_string())?;
    if c.decrypt_inout_detached(&Nonce::from(n), AAD, (&mut out[start..]).into(), &tag).is_err() {
        out.truncate(start);
        return Err("media: segment authentication failed".into());
    }
    Ok(())
}

/// Same, but strips Padmé padding using plain_len (index/is_last derived from the layout).
pub fn media_decrypt_segment_trimmed(key: Vec<u8>, header: Vec<u8>, plain_len: u64, index: u64, segment_ct: Vec<u8>) -> Res<Vec<u8>> {
    let l = media_layout(plain_len);
    if index >= l.segments {
        return Err("media: segment index out of range".into());
    }
    let mut pt = media_decrypt_segment(key, header, index, index + 1 == l.segments, segment_ct)?;
    let start = index * SEGMENT as u64;
    let keep = plain_len.saturating_sub(start).min(pt.len() as u64) as usize;
    pt.truncate(keep);
    Ok(pt)
}

/// Decrypt a whole blob (verifies length, every tag and the last flag).
pub fn media_decrypt(key: Vec<u8>, plain_len: u64, blob: Vec<u8>) -> Res<Vec<u8>> {
    let l = media_layout(plain_len);
    if blob.len() as u64 != l.cipher_len || blob[0] != 1 {
        return Err("media: unexpected ciphertext length".into());
    }
    let c = Aes256Gcm::new_from_slice(&key).map_err(|_| "media: key must be 32 bytes".to_string())?;
    let mut out = Vec::with_capacity(l.padded_len as usize);
    for i in 0..l.segments {
        let (s, e) = media_segment_range(plain_len, i)?;
        open_seg_into(&c, &blob[1..HEADER], i, i + 1 == l.segments, &blob[s as usize..e as usize], &mut out)?;
    }
    out.truncate(plain_len as usize);
    Ok(out)
}

pub fn media_sha256(data: Vec<u8>) -> Vec<u8> {
    sha256(&data).to_vec()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn data(n: usize) -> Vec<u8> {
        (0..n).map(|i| (i * 31 % 251) as u8).collect()
    }

    #[test]
    fn roundtrip_various_sizes() {
        for n in [0usize, 1, 100, SEGMENT - 1, SEGMENT, SEGMENT + 1, 3 * SEGMENT + 17, 700_000] {
            let k = media_generate_key();
            let pt = data(n);
            let (blob, info) = media_encrypt(k.clone(), pt.clone()).unwrap();
            assert_eq!(blob.len() as u64, info.cipher_len, "n={n}");
            assert_eq!(info.cipher_sha256, sha256(&blob).to_vec());
            assert_eq!(media_decrypt(k, n as u64, blob).unwrap(), pt, "n={n}");
        }
    }

    #[test]
    fn streaming_matches_layout_and_digest() {
        let k = media_generate_key();
        let pt = data(5 * SEGMENT + 123);
        let mut e = MediaEncryptor::new(k.clone(), pt.len() as u64).unwrap();
        let mut blob = Vec::new();
        for ch in pt.chunks(10_007) {
            blob.extend_from_slice(&e.push(ch.to_vec()).unwrap());
        }
        let (tail, info) = e.finish().unwrap();
        blob.extend_from_slice(&tail);
        assert_eq!(sha256(&blob).to_vec(), info.cipher_sha256);
        assert_eq!(media_decrypt(k, pt.len() as u64, blob).unwrap(), pt);
    }

    #[test]
    fn padded_size_is_padme() {
        let l = media_layout(1_000_000);
        assert_eq!(l.padded_len, padme(1_000_000));
        assert!(l.padded_len >= 1_000_000 && l.padded_len as f64 <= 1_000_000.0 * 1.12);
    }

    #[test]
    fn random_access_segment() {
        let k = media_generate_key();
        let pt = data(4 * SEGMENT + 500);
        let (blob, _) = media_encrypt(k.clone(), pt.clone()).unwrap();
        let (a, b) = media_segments_for_plain_range(pt.len() as u64, 2 * SEGMENT as u64 + 5, 2 * SEGMENT as u64 + 9).unwrap();
        assert_eq!((a, b), (2, 2));
        let (s, e) = media_segment_range(pt.len() as u64, 2).unwrap();
        let seg = media_decrypt_segment_trimmed(k.clone(), blob[..HEADER].to_vec(), pt.len() as u64, 2, blob[s as usize..e as usize].to_vec()).unwrap();
        assert_eq!(seg, pt[2 * SEGMENT..3 * SEGMENT]);
        // last segment trimmed
        let li = media_layout(pt.len() as u64).segments - 1;
        let (s, e) = media_segment_range(pt.len() as u64, li).unwrap();
        let seg = media_decrypt_segment_trimmed(k, blob[..HEADER].to_vec(), pt.len() as u64, li, blob[s as usize..e as usize].to_vec()).unwrap();
        assert_eq!(seg, pt[li as usize * SEGMENT..]);
    }

    #[test]
    fn tamper_reorder_truncate_detected() {
        let k = media_generate_key();
        let pt = data(3 * SEGMENT);
        let (blob, _) = media_encrypt(k.clone(), pt.clone()).unwrap();
        let n = pt.len() as u64;
        // bit flip
        let mut b = blob.clone();
        b[HEADER + 10] ^= 1;
        assert!(media_decrypt(k.clone(), n, b).is_err());
        // swap segments 0 and 1
        let (s0, e0) = media_segment_range(n, 0).unwrap();
        let (s1, e1) = media_segment_range(n, 1).unwrap();
        let mut b = blob.clone();
        let (x, y) = (blob[s0 as usize..e0 as usize].to_vec(), blob[s1 as usize..e1 as usize].to_vec());
        b[s0 as usize..e0 as usize].copy_from_slice(&y);
        b[s1 as usize..e1 as usize].copy_from_slice(&x);
        assert!(media_decrypt(k.clone(), n, b).is_err());
        // truncation: drop last segment, claim shorter length -> segment 1 is not "last"
        let (s2, _) = media_segment_range(n, 2).unwrap();
        let cut = blob[..s2 as usize].to_vec();
        let shorter = 2 * SEGMENT as u64 - 1000; // layout with 2 segments
        assert!(media_decrypt(k.clone(), shorter, cut).is_err());
        // wrong key
        assert!(media_decrypt(media_generate_key(), n, blob).is_err());
    }
}
