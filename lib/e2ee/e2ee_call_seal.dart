import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../backend/call_api.dart';
import 'e2ee.dart';
import 'e2ee_safety.dart';
import 'e2ee_wire.dart';

/// Sealed call signalling (docs/design/e2ee.html 11) for 1:1 calls.
///
/// Sealing applies only when the setting is on, the server's `calls:sealPlan`
/// names a keyed device to seal to (or every ringable device of the peer is
/// keyed, for the untargeted ring phase), and the signal is a media-bearing
/// kind. Anything else returns null and the caller sends today's plaintext
/// signal unchanged, which is what keeps old builds calling new ones.
///
/// Envelope (the HPKE plaintext, signed by the sender's device key whose
/// credential chains to the sender's pinned ASK): `{v, k: kind, c: callId,
/// p: payload, fp: [DTLS fingerprints of p.sdp]}`. AAD binds call, kind, both
/// users and both devices, so a row cannot be replayed under another header.
/// The receiver also recomputes the SDP's fingerprints and requires them to
/// equal the sealed list (the binding of 11).
///
/// Group calls, huddles and Jungle Fist keep their plaintext paths.
class E2eeCallSealer implements CallSignalSealer {
  E2eeCallSealer({
    required this.e2ee,
    required this.api,
    required this.userId,
    required this.enabled,
    this.safety,
  });

  final E2ee e2ee;
  final CallApi api;
  final String? Function() userId;
  final bool Function() enabled;
  final E2eeSafety? Function()? safety;

  /// Kinds that carry SDP, ICE or call state. Mirrors `SEALABLE_KINDS` in
  /// backend/convex/calls.ts; invite, ringing, bye, reject, cancel, taken and
  /// handoff-prepare/takeover stay readable because the server acts on them.
  static const sealableKinds = {
    'offer', 'answer', 'ice', 'ice-batch', 'state', 'handoff-offer',
    'handoff-answer', 'restart-request', 'restart-offer', 'restart-answer',
    'renegotiate', 'reoffer', 'reanswer',
  };

  static const _cap = 20;
  final Map<String, Future<_Plan?>> _plans = {};
  final Set<String> _sealedCalls = {};

  /// True once a sealed signal was sent or opened for [callId].
  @override
  bool isSealed(String callId) => _sealedCalls.contains(callId);

  Future<_Plan?> _plan(String callId) {
    return _plans.putIfAbsent(callId, () async {
      while (_plans.length > _cap) {
        _plans.remove(_plans.keys.first);
      }
      final raw = await api.sealPlan(callId);
      final p = raw == null ? null : _Plan.parse(raw);
      return p;
    }).then((p) {
      if (p == null) _plans.remove(callId);
      return p;
    });
  }

  static Uint8List aad({
    required String callId,
    required String kind,
    required String from,
    required String to,
    required String toDevice,
    required String fromDevice,
  }) =>
      Uint8List.fromList(
        utf8.encode('mh-call-v1|$callId|$kind|$from|$to|$toDevice|$fromDevice'),
      );

  static final _fpLine = RegExp(
    r'a=fingerprint:([A-Za-z0-9-]+)\s+([0-9A-Fa-f:]+)',
  );

  /// "sha-256 AB:CD..." for every distinct `a=fingerprint` line, in order.
  static List<String> sdpFingerprints(String sdp) {
    final out = <String>[];
    for (final m in _fpLine.allMatches(sdp)) {
      final f = '${m[1]!.toLowerCase()} ${m[2]!.toUpperCase()}';
      if (!out.contains(f)) out.add(f);
    }
    return out;
  }

  static String? _sdpOf(String payload) {
    try {
      final j = jsonDecode(payload);
      if (j is Map && j['sdp'] is String) return j['sdp'] as String;
    } catch (_) {}
    return null;
  }

  @override
  Future<List<SealedCallSignal>?> seal({
    required String callId,
    required String fromUserId,
    required String toUserId,
    required String kind,
    required String payload,
    String? fromDeviceId,
    String? targetDeviceId,
  }) async {
    if (!enabled() || !E2ee.isSupported) return null;
    if (!sealableKinds.contains(kind) || fromDeviceId == null) return null;
    final plan = await _plan(callId);
    if (plan == null || plan.askPublic == null) return null;
    if (toUserId != plan.peerUserId) return null;
    final pin = await _checkAsk(plan);
    if (!pin) return null;

    final target = targetDeviceId ?? plan.holderDeviceId;
    final List<E2eeDeviceRow> to;
    if (target != null) {
      final d = plan.devices.where((d) => d.deviceId == target).toList();
      if (d.isEmpty) return null;
      to = d;
    } else if (plan.allKeyed && plan.devices.isNotEmpty) {
      to = plan.devices;
    } else {
      return null;
    }

    final sdp = _sdpOf(payload);
    final body = Uint8List.fromList(utf8.encode(jsonEncode({
      'v': 1,
      'k': kind,
      'c': callId,
      'p': payload,
      if (sdp != null) 'fp': sdpFingerprints(sdp),
    })));
    final rows = <SealedCallSignal>[];
    for (final d in to) {
      final sealed = await e2ee.sealSignal(
        targetHpkePub: d.hpkePublic,
        plaintext: body,
        aad: aad(
          callId: callId,
          kind: kind,
          from: fromUserId,
          to: toUserId,
          toDevice: d.deviceId,
          fromDevice: fromDeviceId,
        ),
      );
      rows.add(SealedCallSignal(
        targetDeviceId: d.deviceId,
        sealed: base64Url.encode(sealed),
      ));
    }
    _sealedCalls.add(callId);
    return rows;
  }

  /// The plan's ASK against our TOFU pin. A changed key re-pins (and raises the
  /// DM notice); sealing still goes ahead to the key the server shows now.
  Future<bool> _checkAsk(_Plan plan) async {
    final s = safety?.call();
    if (s != null) await s.observe(plan.peerUserId, plan.askPublic!);
    return true;
  }

  @override
  Future<Map<String, dynamic>?> open(Map<String, dynamic> signal) async {
    final callId = signal['callId']?.toString();
    final kind = signal['kind'] as String?;
    final sealedStr = signal['sealed'] as String?;
    if (callId == null || kind == null) return signal;
    if (sealedStr == null) {
      // A plaintext SDP/ICE signal on a call that already went sealed is a
      // downgrade the server (or anyone on the path) could force.
      if (_sealedCalls.contains(callId) && sealableKinds.contains(kind)) {
        debugPrint('E2eeCallSealer: dropped plaintext $kind on sealed call');
        return null;
      }
      return signal;
    }
    final me = userId();
    final from = signal['fromUserId']?.toString();
    final fromDevice = signal['fromDeviceId'] as String?;
    final toDevice = signal['targetDeviceId'] as String?;
    if (me == null || from == null || fromDevice == null || toDevice == null) {
      return null;
    }
    if (!sealableKinds.contains(kind)) return null;
    final plan = await _plan(callId);
    if (plan == null || plan.askPublic == null || plan.peerUserId != from) {
      return null;
    }
    final s = safety?.call();
    final pinned = s == null ? null : await s.pinnedAsk(from);
    if (pinned != null && !listEquals(pinned, plan.askPublic)) {
      // The server shows a different key than the one we trust.
      await s!.observe(from, plan.askPublic!);
      return null;
    }
    final opened = await e2ee.openSignal(
      sealed: Uint8List.fromList(base64Url.decode(sealedStr)),
      aad: aad(
        callId: callId,
        kind: kind,
        from: from,
        to: me,
        toDevice: toDevice,
        fromDevice: fromDevice,
      ),
      pins: [E2eePinnedAsk(userId: from, askPub: pinned ?? plan.askPublic!)],
    );
    if (opened.senderUserId != from) return null;
    final dev = plan.devices.where((d) => d.deviceId == fromDevice).toList();
    if (dev.isEmpty || !listEquals(dev.first.sigPublic, opened.senderDeviceSigPub)) {
      return null;
    }
    final Object? j = jsonDecode(utf8.decode(opened.payload));
    if (j is! Map || j['k'] != kind || j['c'] != callId || j['p'] is! String) {
      return null;
    }
    final payload = j['p'] as String;
    final sdp = _sdpOf(payload);
    if (sdp != null) {
      final sealedFp = [for (final f in (j['fp'] as List? ?? const [])) '$f'];
      final actual = sdpFingerprints(sdp);
      if (actual.isEmpty ||
          sealedFp.length != actual.length ||
          !sealedFp.every(actual.contains)) {
        debugPrint('E2eeCallSealer: DTLS fingerprint mismatch, rejected $kind');
        return null;
      }
    }
    _sealedCalls.add(callId);
    return {...signal, 'payload': payload};
  }
}

class _Plan {
  _Plan({
    required this.peerUserId,
    required this.askPublic,
    required this.allKeyed,
    required this.holderDeviceId,
    required this.devices,
  });
  final String peerUserId;
  final Uint8List? askPublic;
  final bool allKeyed;
  final String? holderDeviceId;
  final List<E2eeDeviceRow> devices;

  static _Plan? parse(Map<String, dynamic> m) {
    final peer = m['peerUserId']?.toString();
    if (peer == null) return null;
    return _Plan(
      peerUserId: peer,
      askPublic: E2eeWire.readBytes(m['askPublic']),
      allKeyed: m['allKeyed'] == true,
      holderDeviceId: m['holderDeviceId']?.toString(),
      devices: [
        for (final d in (m['devices'] as List? ?? const []))
          if (d is Map)
            E2eeDeviceRow(
              deviceKeyId: '',
              deviceId: d['deviceId'].toString(),
              sigPublic: E2eeWire.readBytes(d['sigPublic']) ?? Uint8List(0),
              hpkePublic: E2eeWire.readBytes(d['hpkePublic']) ?? Uint8List(0),
              credential: E2eeWire.readBytes(d['credential']) ?? Uint8List(0),
            ),
      ],
    );
  }
}
