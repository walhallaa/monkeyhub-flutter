//! Ciphersuite gate. See README "PQ gate".

use crate::util::Res;
use openmls::prelude::Ciphersuite;

/// MLS_128_DHKEMX25519_AES128GCM_SHA256_Ed25519 (RFC 9420, code point 0x0001).
pub const SUITE_CLASSIC: u16 = 0x0001;
/// MLS_128_MLKEM768X25519_AES128GCM_SHA256_Ed25519 (draft-ietf-mls-pq-ciphersuites, provisional
/// code point 0x004F): X-Wing style ML-KEM-768 + X25519 hybrid KEM, Ed25519 signatures.
pub const SUITE_PQ_HYBRID: u16 = 0x004F;

/// Default for new groups: classic. The hybrid PQ suite works (feature `pq`) but its code point is
/// still provisional (draft-ietf-mls-pq-ciphersuites), and group state persisted under a code point
/// that later changes would strand every room. Flip this once the draft is final; existing groups
/// move with one ReInit (docs/design/e2ee.html section 4.1, decision 2026-12-05).
pub const PQ_SUITE_FINAL: bool = false;

pub fn default_suite() -> u16 {
    if cfg!(feature = "pq") && PQ_SUITE_FINAL {
        SUITE_PQ_HYBRID
    } else {
        SUITE_CLASSIC
    }
}

pub fn supported_suites() -> Vec<u16> {
    let mut v = vec![SUITE_CLASSIC];
    if cfg!(feature = "pq") {
        v.push(SUITE_PQ_HYBRID);
    }
    v
}

#[cfg_attr(not(feature = "storage"), allow(dead_code))]
pub(crate) fn to_suite(id: u16) -> Res<Ciphersuite> {
    match id {
        SUITE_CLASSIC => Ok(Ciphersuite::MLS_128_DHKEMX25519_AES128GCM_SHA256_Ed25519),
        #[cfg(feature = "pq")]
        SUITE_PQ_HYBRID => Ok(Ciphersuite::MLS_128_MLKEM768X25519_AES128GCM_SHA256_Ed25519),
        _ => Err(format!("unsupported ciphersuite 0x{id:04x}")),
    }
}
