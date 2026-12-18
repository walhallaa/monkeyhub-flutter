import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding, AppLifecycleState;
import 'package:package_info_plus/package_info_plus.dart';

import '../auth/session_guard.dart';
import '../backend/chat_api.dart';
import '../calls/native_call_handler.dart';
import '../diagnostics/diag_log.dart';
import '../env.dart';
import 'device_identity.dart';
import 'push_key.dart';
import 'permission_latch.dart';
import 'web_push.dart';
import '../ui/foundation/caps.dart';
import '../ui/foundation/channels.dart';

/// This device's side of push notifications.
///
/// There is no push SDK. The app registers directly with APNs (iOS and macOS)
/// and FCM (Android), uploads the resulting tokens to Convex, and the backend talks to
/// Apple and Google itself — see backend/convex/push.ts. Everything visible is
/// rendered by our own native code, which is what makes grouping, collapse and
/// per-room dismissal possible.
///
/// Three channels, all installed natively:
///   monkeyhub/notifications  the alert token, the permission prompt, the
///                            visible room, and dismissal (iOS, Android and
///                            macOS; on macOS also `getApnsEnvironment`)
///   monkeyhub/voip           the PushKit token, iOS only
///   monkeyhub/fcm            the FCM token, Android only
///
/// The payload keys this file reads (`roomId`, `kind`) are a cross-language
/// contract with push.ts, AppDelegate.swift, ChatNotifications.kt and
/// web/mh-push-sw.js, pinned by test/push_payload_contract_test.dart.
class PushManager {
  PushManager._();
  static final PushManager instance = PushManager._();

  bool _initialized = false;

  /// Where a room-bearing notification tap lands.
  ///
  /// [focus] is the optional "and then show this" hint — `data.focus` off the
  /// payload, forwarded by both native handlers alongside the roomId. Named
  /// and optional rather than a second positional, so a plain
  /// `void Function(String)` is still assignable here: the web and in-app
  /// notifier bridges hand over the same handler and neither has a focus to
  /// pass.
  void Function(String roomId, {String? focus})? _onOpenRoom;
  VoidCallback? _onOpenRequests;
  VoidCallback? _onOpenGames;
  VoidCallback? _onOpenGameResult;
  void Function(Map<String, String> data)? _onBananaAnswer;
  void Function(String momentId, {bool comments})? _onOpenMoment;
  String? Function()? _activeRoomIdProvider;

  /// The language the app SETTLED on, reported by app.dart's `MaterialApp`
  /// builder — which is the only place the answer exists, since neither the
  /// device language nor the user's override is it on its own.
  ///
  /// Held rather than read on demand because nothing outside a `BuildContext`
  /// can ask Flutter what it resolved.
  String? _appLocale;

  /// What [syncDeviceContext] last successfully wrote, so a resume that
  /// changed nothing costs no round trip. Null until the first upload.
  String? _syncedLocale;
  int? _syncedTzOffset;

  // iOS PushKit channel — installed in ios/Runner/AppDelegate.swift. Dart
  // calls `getToken` after login; the channel also pushes `onTokenUpdated`
  // when iOS rotates the token.
  static const MethodChannel _voipChannel = Channels.voip;
  // Android FCM channel — installed in MainActivity.kt. Mirrors the iOS
  // PushKit channel; Dart calls `getToken` after login. No rotation
  // callback — the next login picks up a refreshed token.
  static const MethodChannel _fcmChannel = MethodChannel('monkeyhub/fcm');
  // The alert-push channel: token, permission, active room, dismissal.
  // Installed in AppDelegate.swift and MainActivity.kt.
  static const MethodChannel _notifChannel =
      MethodChannel('monkeyhub/notifications');
  ChatApi? _api;
  String? _userId;
  String? _deviceId;
  String? _deviceName;
  // Most recent iOS PushKit token seen via the `onTokenUpdated` callback.
  // PushKit can hand us the token before the user logs in (it arrives at
  // launch), so we stash it here and flush it during [login] — otherwise a
  // cold-launch token would be dropped and the device would never register a
  // VoIP token, so the phone would never ring.
  String? _pendingVoipToken;
  // Same story for the ordinary APNs token: iOS issues it moments after
  // launch, long before anyone signs in.
  String? _pendingApnsToken;

  /// Push tokens are only available on iOS / Android. Other platforms still
  /// participate in the device registry (for the "Move call here" pill) but
  /// have no wake-up path — desktop relies on the live subscription, and web
  /// registers a Web Push subscription separately (see lib/push/web_push.dart).
  ///
  /// `kIsWeb` is a compile-time const, so on web the `&&` short-circuits
  /// before `Platform.*` (dart:io) is touched — evaluating it on web throws.
  bool get _pushSupported => Caps.nativeMobile;

  /// macOS: an APNs ALERT token on the `monkeyhub/notifications` channel
  /// (macos/Runner/AppDelegate.swift). No PushKit; the Notification Service
  /// Extension and its push inbox are gated separately ([_pushInboxSupported]).
  ///
  /// Kept apart from [_pushSupported] rather than folded into it, because that
  /// one also gates the inbox paths, and because `flutter test` runs on a macOS
  /// host: widening it would send every test's room open down a channel that
  /// isn't there.
  bool get _isMacPush => Caps.macOS;

  /// Whether a Notification Service Extension parks pushes for the app to
  /// take ([takePushInbox]): the phones, and a Mac since it got the iPhone's
  /// extension. Not under `flutter test`, whose host is often a Mac with no
  /// native handler behind the channel.
  bool get _pushInboxSupported =>
      _pushSupported ||
      (_isMacPush && !Platform.environment.containsKey('FLUTTER_TEST'));

  /// Whether this platform registers an OS alert token at all.
  bool get _alertPushSupported => _pushSupported || _isMacPush;

  /// The last APNs upload from this Mac went through. Cleared on logout.
  bool _macTokenRegistered = false;

  /// The OS notification permission as last read on this Mac.
  bool _macAlertsAuthorized = false;

  /// The user's per-device notification switch ([optOut] / [optIn]).
  bool _alertsOptedOut = false;

  /// True when the OS is delivering message banners to this Mac: a token is
  /// registered, notifications are allowed, and the user has not switched
  /// them off. [MessageAlerts] reads it to stay quiet while the window is not
  /// in front of the user, because then the OS banner's own sound is already
  /// the alert, and both would be the same message twice.
  ///
  /// False everywhere else, and on a Mac whose push is not working (no
  /// entitlement in the profile, permission denied), so the in-app ping keeps
  /// covering exactly the cases the OS cannot.
  bool get osDeliversMessageAlerts =>
      _isMacPush &&
      _userId != null &&
      _macTokenRegistered &&
      _macAlertsAuthorized &&
      !_alertsOptedOut;

  /// Exposed so [CallService] can stamp the deviceId on accept/reject
  /// so the backend's `taken` signal includes a `byDeviceId` field —
  /// which lets the accepting device filter its own echo.
  String? get deviceId => _deviceId;
  String? get deviceName => _deviceName;

  /// Where a friend-request / approval notification tap should land. Those
  /// pushes have no room to open, so without this a tap just raised the app
  /// and left the user wherever they were.
  void setOnOpenRequests(VoidCallback handler) {
    _onOpenRequests = handler;
  }

  /// Where a daily-games nudge tap should land: the Feed, with the games shelf
  /// open. Same shape as [setOnOpenRequests] — the push carries no room, so
  /// without this a tap merely raises the app.
  void setOnOpenGames(VoidCallback handler) {
    _onOpenGames = handler;
  }

  /// Where a friend's shared game result tap should land: the Feed's Activity
  /// board, where the result is listed. Falls back to the games shelf if no
  /// handler is wired.
  void setOnOpenGameResult(VoidCallback handler) {
    _onOpenGameResult = handler;
  }

  /// Where a tap on a banana-request answer ("Mom said yes!") lands. [data]
  /// is the push's own payload: `type: "bananaRequest"`, `requestId`, `item`,
  /// `status` (`approved` | `gifted` | `declined`), `guardianId` and
  /// `guardianName`. See `BananaAnswerPush` in
  /// lib/family/banana_requests_strip.dart.
  void setOnBananaAnswer(void Function(Map<String, String> data) handler) {
    _onBananaAnswer = handler;
  }

  /// Where a friend-activity tap should land: the Feed, with that moment's
  /// viewer open on top of it.
  ///
  /// Unlike [setOnOpenGames] this one carries an argument, because the whole
  /// point of the notification is that it names a particular card — landing on
  /// today's board and leaving the person to find the photo they were just
  /// shown is the outcome this exists to avoid. See socialPush.ts.
  void setOnOpenMoment(
      void Function(String momentId, {bool comments}) handler) {
    _onOpenMoment = handler;
  }

  /// Bind a new room-open handler (call after the navigator is mounted).
  /// Safe to call any number of times — the latest wins.
  void setOnOpenRoom(void Function(String roomId, {String? focus}) handler) {
    _onOpenRoom = handler;
  }

  /// Wire the backend API so [login] can upload push tokens. Called from
  /// app.dart once `ChatApi` is constructed.
  void attachApi(ChatApi api) {
    _api = api;
  }

  /// Provide a callback that returns the currently-open room id (or null).
  ///
  /// Retained for the in-app callers that still ask. Foreground suppression
  /// itself no longer reads this: the native side needs the answer inside a
  /// completion handler it must not block, so [setActiveRoom] pushes the value
  /// down instead of the platform pulling it back up.
  void setActiveRoomIdProvider(String? Function() provider) {
    _activeRoomIdProvider = provider;
  }

  /// Tell the platform which room is on screen, so a push for a conversation
  /// the user is already reading doesn't produce a banner on top of it.
  ///
  /// Pass null when leaving a room. Cheap enough to call on every open/close.
  Future<void> setActiveRoom(String? roomId) async {
    if (kIsWeb) return;
    try {
      await _notifChannel.invokeMethod('setActiveRoom', {'roomId': roomId});
    } on MissingPluginException {
      // Desktop — no notification surface to suppress.
    } catch (e) {
      debugPrint('PushManager.setActiveRoom failed: $e');
    }
  }

  Future<void> initialize({
    void Function(String roomId, {String? focus})? onOpenRoom,
    ChatApi? api,
  }) async {
    if (onOpenRoom != null) _onOpenRoom = onOpenRoom;
    if (api != null) _api = api;
    if (_initialized) return;
    if (!_alertPushSupported) {
      _initialized = true; // nothing native to wire up on desktop/web
      // Retire the previous vendor's service worker, which would otherwise
      // keep its own live subscription and deliver alongside ours. No-op
      // everywhere but the browser.
      WebPush.unregisterLegacy();
      return;
    }
    try {
      _notifChannel.setMethodCallHandler(_handleNotifCall);
      // Drain anything that fired before this handler existed — the APNs token
      // arrives at launch, and a tap can BE the launch. Calling in also flips
      // the native side to direct delivery from here on.
      await _drainPendingNotifEvents();
      if (_isMacPush) {
        // No PushKit and no fallback ringer on the Mac: nothing below applies.
        _initialized = true;
        return;
      }

      // Watch for iOS PushKit token rotation. Forward the new token to the
      // backend if a user is currently logged in.
      _voipChannel.setMethodCallHandler((call) async {
        if (call.method == 'onTokenUpdated') {
          final args = (call.arguments as Map?) ?? const {};
          final token = args['token'] as String?;
          // Always remember the latest token, even if no user is logged in
          // yet — [login] flushes it. _uploadVoipToken is a no-op until a
          // user/deviceId exist, so this is the only thing that keeps a
          // pre-login token from being lost.
          if (token != null && token.isNotEmpty) _pendingVoipToken = token;
          await _uploadVoipToken(token);
          return null;
        }
        // Answer/decline on AppDelegate's fallback CallKit card (shown when
        // the flutter_callkit_incoming plugin wasn't registered in time to
        // handle a VoIP push) — bridge into the normal call flow. Events
        // that fired before this handler existed are drained separately via
        // `takePendingEvents` in NativeCallHandler.
        if (call.method == 'onFallbackAnswer' ||
            call.method == 'onFallbackDecline') {
          final args = (call.arguments as Map?) ?? const {};
          final callId = args['callId']?.toString();
          if (callId != null && callId.isNotEmpty) {
            if (call.method == 'onFallbackAnswer') {
              await NativeCallHandler.instance.handleFallbackAnswer(callId);
            } else {
              await NativeCallHandler.instance.handleFallbackDecline(callId);
            }
          }
          return null;
        }
        if (call.method == 'onProviderReset') {
          // The system reset AppDelegate's fallback CXProvider — every
          // native card is gone; tear any live call fully down so the
          // WebRTC session (and mic) doesn't survive headless.
          await NativeCallHandler.instance.handleProviderReset();
          return null;
        }
        return null;
      });
      _initialized = true;
    } catch (e) {
      debugPrint('PushManager init failed: $e');
    }
  }

  /// Handles the notification channel's calls from native: the alert token
  /// and the two tap destinations.
  Future<dynamic> _handleNotifCall(MethodCall call) async {
    switch (call.method) {
      case 'onApnsTokenUpdated':
        final args = (call.arguments as Map?) ?? const {};
        final token = args['token'] as String?;
        if (token != null && token.isNotEmpty) _pendingApnsToken = token;
        await _uploadApnsToken(token);
        return null;
      case 'onOpenRoom':
        final args = (call.arguments as Map?) ?? const {};
        final roomId = args['roomId']?.toString();
        // `focus` is absent on every ordinary message tap and empty is the
        // same as absent — both platforms send "" rather than omitting the
        // key, because a missing extra and an empty one are the same thing to
        // an Android Bundle and spelling it one way on each side is how these
        // contracts rot.
        final focus = args['focus']?.toString();
        if (roomId != null && roomId.isNotEmpty) {
          _onOpenRoom?.call(
            roomId,
            focus: (focus == null || focus.isEmpty) ? null : focus,
          );
        }
        return null;
      case 'onOpenRequests':
        // A banana answer rides the approval channel with its fields packed
        // into `focus` as `banana?<query>` (backend `answerData`), so the
        // native handlers need no banana vocabulary of their own.
        final focus = ((call.arguments as Map?)?['focus'] ?? '').toString();
        if (focus.startsWith('banana?') && _onBananaAnswer != null) {
          _onBananaAnswer!(Uri.splitQueryString(focus.substring(7)));
          return null;
        }
        _onOpenRequests?.call();
        return null;
      case 'onOpenGames':
        _onOpenGames?.call();
        return null;
      case 'onOpenGameResult':
        (_onOpenGameResult ?? _onOpenGames)?.call();
        return null;
      case 'onOpenBananaRequest':
        final args = (call.arguments as Map?) ?? const {};
        _onBananaAnswer?.call({
          for (final e in args.entries) e.key.toString(): e.value?.toString() ?? '',
        });
        return null;
      case 'onOpenMoment':
        final args = (call.arguments as Map?) ?? const {};
        final momentId = args['momentId']?.toString();
        if (momentId != null && momentId.isNotEmpty) {
          // "comments" for a comment or reply push; anything else, or
          // nothing, just opens the card.
          _onOpenMoment?.call(
            momentId,
            comments: args['focus']?.toString() == 'comments',
          );
        }
        return null;
    }
    return null;
  }

  /// Replay events the platform queued before Dart had a handler. Each entry
  /// is the original argument map plus a `method` key.
  Future<void> _drainPendingNotifEvents() async {
    try {
      final events =
          await _notifChannel.invokeMethod<List<dynamic>>('takePendingEvents');
      for (final raw in events ?? const []) {
        final map = (raw as Map).cast<dynamic, dynamic>();
        final method = map['method']?.toString();
        if (method == null) continue;
        await _handleNotifCall(MethodCall(method, map));
      }
    } on MissingPluginException {
      // Desktop — the channel isn't installed there.
    } catch (e) {
      debugPrint('PushManager: takePendingEvents failed: $e');
    }
  }

  /// Take everything the native notification handlers have staged since the
  /// last call, and empty the inbox.
  ///
  /// Each entry is the push's own `data` map, verbatim — the raw strings that
  /// arrived, not a serialised message. That is deliberate: Kotlin and Swift
  /// hold that map already and can write it without knowing anything about
  /// `ChatMessage`, so the model's shape stays in one language. Dart is the
  /// only side that turns it into a bubble (see
  /// `ChatRepository.takePushedMessages`).
  ///
  /// Destructive by design. A stub is a stand-in for the round trip that is
  /// about to happen, not a second store of truth — if the app dies before the
  /// transcript lands, the stub should die with it and the next launch should
  /// paint the cache and ask the server like always.
  /// Stands in for the native inbox under `flutter test`, where
  /// [_pushSupported] is false — the host is macOS or Linux — and no native
  /// handler exists to have staged anything.
  ///
  /// The alternative was leaving the platform guard off so a mocked
  /// `MethodChannel` could be reached, which would mean every room open on
  /// desktop throwing and catching a `MissingPluginException` to answer a
  /// question the compiler already knows. The channel's own name stays pinned
  /// across the four languages that speak it by
  /// test/push_payload_contract_test.dart.
  @visibleForTesting
  static Future<List<Map<String, String>>> Function()? debugInboxReader;

  Future<List<Map<String, String>>> takePushInbox() async {
    final stub = debugInboxReader;
    if (stub != null) return stub();
    // Desktop and web stage nothing — there is no native handler and no disk
    // cache to seed. Checked rather than left to the MissingPluginException
    // below, because this runs on every room open and an exception per open is
    // a silly price for a question with a compile-time answer.
    if (!_pushInboxSupported) return const [];
    try {
      final rows =
          await _notifChannel.invokeMethod<List<dynamic>>('takePushInbox');
      return [
        for (final raw in rows ?? const [])
          if (raw is Map)
            {
              for (final e in raw.entries)
                e.key.toString(): e.value?.toString() ?? '',
            },
      ];
    } on MissingPluginException {
      // Desktop and web — no native handler, and no disk cache to seed either.
      return const [];
    } catch (e) {
      debugPrint('PushManager: takePushInbox failed: $e');
      return const [];
    }
  }

  /// Drop everything staged, without handing it to anyone.
  ///
  /// For a sign-out: the staged rows are message text belonging to the account
  /// that is leaving, and the native side stages them under no user id at all
  /// — it has none to stage them under.
  Future<void> clearPushInbox() async {
    if (!_pushInboxSupported) return;
    try {
      await _notifChannel.invokeMethod('clearPushInbox');
    } on MissingPluginException {
      // Desktop and web — nothing stages anything there.
    } catch (e) {
      debugPrint('PushManager: clearPushInbox failed: $e');
    }
  }

  /// Bind this device's push tokens to a Convex userId.
  Future<void> login(String userId) async {
    _userId = userId;
    _deviceId = await DeviceIdentity.ensure();
    _deviceName = await DeviceIdentity.displayName();
    // FIRST, ahead of the permission prompt and the token fetch, because both
    // of those can block for as long as they like — the prompt waits on a human
    // and has been seen to never return at all on a headless cold start (see
    // app.dart's note on this method). This was the LAST line of the method,
    // which made the one fact the daily nudge cannot work without the first
    // thing a slow login dropped. It creates the device row on its own, so
    // nothing below depends on having run first.
    await syncDeviceContext(force: true);
    if (_alertPushSupported && _initialized) {
      await _maybeRequestNotificationPermission();
    }
    // Upload push tokens. Failures here are non-fatal — the app still works,
    // it just won't be woken; the next resume retries.
    // kIsWeb first so Platform.* (dart:io) is never evaluated on web, where it
    // throws — web falls through to the no-push registration path.
    if (Caps.nativeMobile) {
      await refreshTokens();
    } else if (_isMacPush) {
      // The plain device row first, exactly as before this Mac had push, so a
      // profile without the push entitlement (no token ever arrives) still
      // leaves the "Move call here" pill able to name it. Then the APNs token.
      await _registerNoPushDevice();
      await refreshTokens();
    } else {
      // macOS / Windows / Linux / Web — register the device row so the
      // active-call subscription can label this device in the pill,
      // even though there's no native push wake path.
      await _registerNoPushDevice();
      // …and on web, additionally claim a Web Push subscription so a closed
      // tab still gets banners.
      await _registerWebPush();
    }
  }

  /// Subscribe this browser to Web Push and hand the backend what it needs to
  /// encrypt for it.
  ///
  /// Silently does nothing when the user hasn't granted notification
  /// permission — [WebPush.subscribe] refuses rather than prompting, because a
  /// permission prompt belongs to a user gesture (see `App._primeAlerts`), not
  /// to sign-in. The next login or gesture picks it up.
  Future<void> _registerWebPush() async {
    if (!kIsWeb) return;
    final userId = _userId;
    final api = _api;
    final deviceId = _deviceId;
    if (userId == null || api == null || deviceId == null) return;
    final key = Env.vapidPublicKey;
    if (key.isEmpty) {
      debugPrint('PushManager: VAPID_PUBLIC_KEY unset — web push disabled');
      return;
    }
    try {
      final sub = await WebPush.subscribe(key);
      if (sub == null) return;
      await api.setWebPushSubscription(
        userId: userId,
        deviceId: deviceId,
        endpoint: sub.endpoint,
        p256dh: sub.p256dh,
        auth: sub.auth,
        deviceName: _deviceName,
      );
    } catch (e) {
      debugPrint('PushManager: web push registration failed: $e');
    }
  }

  /// Re-attempt the web subscription after the user grants permission from a
  /// gesture. No-op off web, and idempotent — the browser hands back the same
  /// subscription when the key matches.
  Future<void> registerWebPushAfterPermission() => _registerWebPush();

  /// Asks for the OS notification permission at most once per process, and
  /// only when asking can still produce a prompt. The rule, and the
  /// battery-draining loop it exists to prevent, are documented on
  /// [PermissionLatch] — it lives in its own file because that invariant
  /// deserves a test, and this one is unreachable from a unit test.
  ///
  /// The native side refuses independently once
  /// `shouldShowRequestPermissionRationale` says an ask would be pointless;
  /// this is the belt to that pair of braces.
  late final PermissionLatch _permission = PermissionLatch(
    readStatus: () =>
        _notifChannel.invokeMethod<String>('authorizationStatus'),
    request: () => _notifChannel.invokeMethod<bool>('requestAuthorization'),
    // With the pre-warmed engine, login() also runs during headless background
    // launches (a VoIP-push cold start), where prompting is impossible; the
    // next foreground resume re-invokes this via [refreshTokens].
    isForeground: () {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      return lifecycle == null || lifecycle == AppLifecycleState.resumed;
    },
  );

  Future<void> _maybeRequestNotificationPermission() => _permission.maybeAsk();

  /// This device's UTC offset, right now, in minutes.
  ///
  /// Read at the moment of use rather than cached: it moves under us on a
  /// flight and twice a year for daylight saving, and the whole value of
  /// sending it with a token is that the token's row is never the stale one.
  int get _tzOffsetMinutes => DateTime.now().timeZoneOffset.inMinutes;

  Future<void> _registerNoPushDevice() async {
    final userId = _userId;
    final api = _api;
    final deviceId = _deviceId;
    if (userId == null || api == null || deviceId == null) return;
    try {
      await api.registerDevice(
        userId: userId,
        deviceId: deviceId,
        platform: DeviceIdentity.platformTag(),
        deviceName: _deviceName,
      );
    } catch (e) {
      debugPrint('PushManager: registerDevice failed: $e');
    }
  }

  Future<void> _uploadVoipToken(String? token) async {
    final userId = _userId;
    final api = _api;
    final deviceId = _deviceId;
    if (userId == null ||
        api == null ||
        deviceId == null ||
        token == null ||
        token.isEmpty) {
      return;
    }
    try {
      await api.setVoipToken(
        userId: userId,
        deviceId: deviceId,
        platform: DeviceIdentity.platformTag(),
        token: token,
        deviceName: _deviceName,
        // The token's real APNs environment is fixed by the embedded
        // provisioning profile, not the Dart build mode — a development-
        // profiled Release build issues a *sandbox* token that kDebugMode
        // would mis-tag as production (→ APNs 400 → token cleared). Ask the
        // native side for the authoritative value; fall back to the build-
        // mode heuristic only if it's unavailable (e.g. App Store build).
        apnsEnv: await _resolveApnsEnv(),
        apnsBundle: await _resolveApnsBundle(),
        // Stamped with the token, and duplicated from [syncDeviceContext] on
        // purpose — see the note there. A row with a credential and no time
        // zone is one the daily nudge can push to and cannot find.
        pushKey: await PushKey.ensureForUpload(),
        locale: _appLocale,
        tzOffsetMinutes: _tzOffsetMinutes,
      );
    } catch (e) {
      debugPrint('PushManager: setVoipToken failed: $e');
    }
  }

  /// The ordinary APNs token — banners, badges and the silent dismiss. A
  /// different token from the PushKit one above, on a different topic, and
  /// they must never be swapped: the backend would get a 400 and clear the
  /// good one.
  Future<void> _uploadApnsToken(String? token) async {
    final userId = _userId;
    final api = _api;
    final deviceId = _deviceId;
    if (userId == null ||
        api == null ||
        deviceId == null ||
        token == null ||
        token.isEmpty) {
      return;
    }
    try {
      await api.setApnsToken(
        userId: userId,
        deviceId: deviceId,
        platform: DeviceIdentity.platformTag(),
        token: token,
        deviceName: _deviceName,
        apnsEnv: await _resolveApnsEnv(),
        apnsBundle: await _resolveApnsBundle(),
        pushKey: await PushKey.ensureForUpload(),
        locale: _appLocale,
        tzOffsetMinutes: _tzOffsetMinutes,
      );
      if (_isMacPush) _macTokenRegistered = true;
    } catch (e) {
      debugPrint('PushManager: setApnsToken failed: $e');
    }
  }

  /// This build's bundle id, which is its APNs topic. The app moved bundles on
  /// 2026-11-24 (chatTest-20241220 → MonkeyChatUIKit) and both live side by
  /// side for a while, so the backend sends each token on the topic of the
  /// build that minted it (`userDevices.apnsBundle`). Null if unavailable: the
  /// backend then uses its default, which is what every older build meant.
  Future<String?> _resolveApnsBundle() async {
    try {
      final id = (await PackageInfo.fromPlatform()).packageName;
      return id.isEmpty ? null : id;
    } catch (_) {
      return null;
    }
  }

  /// Authoritative APNs environment from the embedded provisioning profile
  /// (via AppDelegate), falling back to the build-mode heuristic. Both iOS
  /// tokens are minted under the same profile, so one answer covers both.
  Future<String> _resolveApnsEnv() async {
    try {
      // The Mac has no voip channel; its AppDelegate answers on the
      // notification channel instead, reading Contents/embedded.provisionprofile.
      final channel = _isMacPush ? _notifChannel : _voipChannel;
      final native = await channel.invokeMethod<String>('getApnsEnvironment');
      if (native == 'sandbox' || native == 'production') return native!;
    } catch (e) {
      debugPrint('PushManager: getApnsEnvironment failed: $e');
    }
    return kDebugMode ? 'sandbox' : 'production';
  }

  /// Re-fetch and re-upload push tokens for the current session.
  /// Idempotent and safe to call any time — no-ops until a user/deviceId
  /// exist. Called on app resume so a token the backend cleared (e.g. after
  /// a transient APNs error) is restored without waiting for a cold login.
  Future<void> refreshTokens() async {
    // Web, Windows and Linux have no native token.
    if (!_alertPushSupported) return;
    if (_userId == null) return;
    // Repair a device id that [login] never got. It reads the keychain, which
    // throws `errSecInteractionNotAllowed (-25308)` on a locked phone — the
    // ordinary state during the headless VoIP cold start this method's own
    // doc describes. `_deviceId` then stayed null for the process lifetime and
    // every upload path below early-returned on it, so tokens were never
    // registered at all and the resume that was supposed to fix it bailed on
    // the same null. We are foreground here, so the read succeeds.
    if (_deviceId == null) {
      try {
        _deviceId = await DeviceIdentity.ensure();
        _deviceName ??= await DeviceIdentity.displayName();
      } catch (e) {
        debugPrint('PushManager.refreshTokens: device id still unavailable: $e');
        return;
      }
    }
    // Covers the headless-login case: if the permission ask was skipped
    // because the app wasn't foregrounded, retry it now (resume path).
    // No-op once permission is determined — the OS shows the prompt only once.
    unawaited(_maybeRequestNotificationPermission());
    if (Caps.iOS) {
      // Two independent tokens. A failure to read one must not skip the other:
      // losing the alert token silences chat, losing the PushKit token stops
      // the phone ringing, and they fail for different reasons.
      try {
        final token = await _voipChannel.invokeMethod<String>('getToken') ??
            _pendingVoipToken;
        await _uploadVoipToken(token);
      } catch (e) {
        debugPrint('PushManager.refreshTokens: VoIP fetch failed: $e');
        if (_pendingVoipToken != null) {
          await _uploadVoipToken(_pendingVoipToken);
        }
      }
      try {
        final token =
            await _notifChannel.invokeMethod<String>('getApnsToken') ??
                _pendingApnsToken;
        await _uploadApnsToken(token);
      } catch (e) {
        debugPrint('PushManager.refreshTokens: APNs fetch failed: $e');
        if (_pendingApnsToken != null) {
          await _uploadApnsToken(_pendingApnsToken);
        }
      }
    } else if (_isMacPush) {
      // The alert token only. Read the permission alongside it: it is what
      // [osDeliversMessageAlerts] needs, and a resume is exactly when someone
      // comes back from flipping it in System Settings.
      try {
        final status =
            await _notifChannel.invokeMethod<String>('authorizationStatus');
        _macAlertsAuthorized = status == 'granted' || status == 'provisional';
      } catch (e) {
        debugPrint('PushManager.refreshTokens: authorizationStatus failed: $e');
      }
      try {
        final token =
            await _notifChannel.invokeMethod<String>('getApnsToken') ??
                _pendingApnsToken;
        await _uploadApnsToken(token);
      } catch (e) {
        debugPrint('PushManager.refreshTokens: APNs fetch failed: $e');
        if (_pendingApnsToken != null) {
          await _uploadApnsToken(_pendingApnsToken);
        }
      }
    } else if (Caps.android) {
      // One token covers both ringing and banners on Android.
      try {
        final token = await _fcmChannel.invokeMethod<String>('getToken');
        await _uploadFcmToken(token);
      } catch (e) {
        debugPrint('PushManager.refreshTokens: FCM fetch failed: $e');
      }
    }
  }

  Future<void> _uploadFcmToken(String? token) async {
    final userId = _userId;
    final api = _api;
    final deviceId = _deviceId;
    if (userId == null ||
        api == null ||
        deviceId == null ||
        token == null ||
        token.isEmpty) {
      return;
    }
    try {
      await api.setFcmToken(
        userId: userId,
        deviceId: deviceId,
        platform: DeviceIdentity.platformTag(),
        token: token,
        deviceName: _deviceName,
        pushKey: await PushKey.ensureForUpload(),
        locale: _appLocale,
        tzOffsetMinutes: _tzOffsetMinutes,
      );
    } catch (e) {
      debugPrint('PushManager: setFcmToken failed: $e');
    }
  }

  Future<void> logout() async {
    final userId = _userId;
    final deviceId = _deviceId;
    final api = _api;
    // Deleting the device row is the whole logout: it takes every credential
    // with it, so nothing addressed to this user can reach this device again.
    // Every platform writes one at login (push-capable via set*Token, others
    // via registerDevice).
    if (userId != null && deviceId != null && api != null) {
      try {
        await api.clearDeviceToken(userId: userId, deviceId: deviceId);
      } catch (e, st) {
        debugPrint('PushManager.logout: clearDeviceToken failed: $e');
        // Reported, not just printed. This catch is how a signed-out handset
        // came to keep receiving the account's notifications for months: the
        // call went out with an empty token on EVERY sign-out, failed, and
        // said so nowhere anyone would look.
        //
        // A session loss is the one expected failure and stays quiet. It means
        // either that `auth:logout` won the race and already did this — the
        // two are the same operation from either end now — or that the session
        // was gone before we got here, which no client call can fix and which
        // the senders now handle by checking sessions themselves.
        if (!SessionGuard.isSessionLoss(e)) {
          DiagLog.error('push logout', e, stack: st);
        }
      }
    }
    _userId = null;
    _macTokenRegistered = false;
    _alertsOptedOut = false;
    // Forget what was uploaded, not what was resolved: the language is still
    // whatever this app is running in, but the row it was written to is gone,
    // so the next account must write its own rather than being deduped against
    // the previous one's.
    _syncedLocale = null;
    _syncedTzOffset = null;
    await setActiveRoom(null);
  }

  /// Opt this device IN to receiving pushes. Call when the user toggles
  /// notifications ON in settings.
  ///
  /// A stored preference rather than discarding the token: the token stays
  /// valid, so turning it back on is instant instead of waiting for the OS to
  /// mint a new one. Calls still ring either way — muting chat is not
  /// consenting to miss the phone.
  Future<void> optIn() => _setPushEnabled(true);

  /// Opt this device OUT of alert pushes.
  Future<void> optOut() => _setPushEnabled(false);

  Future<void> _setPushEnabled(bool enabled) async {
    // The intent, recorded before the round trip: if the write fails the
    // backend may keep sending, and a doubled alert is the lesser evil next
    // to a silent one.
    _alertsOptedOut = !enabled;
    final userId = _userId;
    final api = _api;
    final deviceId = _deviceId;
    if (userId == null || api == null || deviceId == null) return;
    try {
      await api.setPushEnabled(
        userId: userId,
        deviceId: deviceId,
        enabled: enabled,
      );
    } catch (e) {
      debugPrint('PushManager: setPushEnabled($enabled) failed: $e');
    }
  }

  /// The daily-games reminder switch, per device.
  ///
  /// Its own upload rather than a flag on [optIn]/[optOut] because it means
  /// something narrower: stop the once-a-day nudge, keep everything else.
  Future<void> setGameReminders(bool enabled) async {
    final userId = _userId;
    final api = _api;
    final deviceId = _deviceId;
    if (userId == null || api == null || deviceId == null) return;
    try {
      await api.setGameReminders(
        userId: userId,
        deviceId: deviceId,
        enabled: enabled,
      );
    } catch (e) {
      debugPrint('PushManager: setGameReminders($enabled) failed: $e');
    }
  }

  /// The friend-activity switch, per device.
  ///
  /// Narrower again than [setGameReminders]: stop hearing about what friends
  /// post and finish, keep the daily reminder and everything anybody sends you
  /// directly.
  Future<void> setFriendActivity(bool enabled) async {
    final userId = _userId;
    final api = _api;
    final deviceId = _deviceId;
    if (userId == null || api == null || deviceId == null) return;
    try {
      await api.setFriendActivity(
        userId: userId,
        deviceId: deviceId,
        enabled: enabled,
      );
    } catch (e) {
      debugPrint('PushManager: setFriendActivity($enabled) failed: $e');
    }
  }

  /// Record the language the app resolved, and upload it if it moved.
  ///
  /// Called from app.dart's `MaterialApp` builder, which reruns on every
  /// language change — an in-app override from the language screen AND a system
  /// language the user changed in Settings, since either one rebuilds it. That
  /// is why this is a push from the widget tree rather than a read out of
  /// [SettingsStore]: the stored override is null for most people, and the
  /// device language may not be one the app ships at all.
  void noteAppLocale(String tag) {
    if (_appLocale == tag) return;
    _appLocale = tag;
    unawaited(syncDeviceContext());
  }

  /// Upload this device's language and UTC offset, if either has changed.
  ///
  /// The backend writes the daily nudge itself, so both are its inputs: the
  /// language decides what the notification says, the offset decides when noon
  /// is here (see backend/convex/dailyNudge.ts).
  ///
  /// Called on login, on every resume, when the day rolls over, and whenever
  /// the resolved language changes — deliberately more often than necessary,
  /// because the two facts move for unrelated reasons and each has a failure
  /// mode the other cannot cover. A language change without a resume is
  /// ordinary. A time-zone change without a language change is a flight, and
  /// the resume as the phone comes off airplane mode is exactly when we learn
  /// about it. Daylight saving is the same shape, twice a year.
  ///
  /// Cheap enough to call that freely because it compares against what it last
  /// wrote and returns without a round trip when nothing moved — which is the
  /// overwhelmingly common case.
  ///
  /// The two values are always read fresh and sent together, so neither can
  /// carry the other's staleness: changing language never re-stamps an old
  /// offset, and landing in a new zone never rewrites the language.
  ///
  /// Every token upload stamps the same two values as well ([ChatApi
  /// .setApnsToken] and friends), which is not redundancy for its own sake.
  /// This method is what keeps the offset CURRENT — it is the only thing that
  /// re-runs when a plane lands or the clocks go back. The token setters are
  /// what keep it PRESENT: the daily nudge finds its audience through
  /// `userDevices.by_tz_offset`, so a row with a live token and no offset is
  /// one the backend can push to and cannot see, and the only call that could
  /// have filled it in is this one — which a login that hung, or an app build
  /// older than the feature, never made.
  ///
  /// [_appLocale] can still be null the first time this runs at cold start, on
  /// a login that beats the first frame. That is fine and deliberate: an absent
  /// locale is not written, the notification falls back to English for that one
  /// day, and `noteAppLocale` sends the real answer as soon as the widget tree
  /// resolves it. The offset — the value that decides whether this device is
  /// reachable at all — never depends on the frame.
  Future<void> syncDeviceContext({bool force = false}) async {
    final userId = _userId;
    final api = _api;
    if (userId == null || api == null) return;
    var deviceId = _deviceId;
    if (deviceId == null) {
      // Same repair as [refreshTokens]: a locked-phone keychain read at cold
      // start can leave this null for the process lifetime otherwise.
      try {
        deviceId = _deviceId = await DeviceIdentity.ensure();
        _deviceName ??= await DeviceIdentity.displayName();
      } catch (e) {
        debugPrint('PushManager.syncDeviceContext: no device id: $e');
        return;
      }
    }
    final locale = _appLocale;
    final tz = DateTime.now().timeZoneOffset.inMinutes;
    if (!force && locale == _syncedLocale && tz == _syncedTzOffset) return;
    try {
      await api.setDeviceContext(
        userId: userId,
        deviceId: deviceId,
        platform: DeviceIdentity.platformTag(),
        deviceName: _deviceName,
        locale: locale,
        tzOffsetMinutes: tz,
      );
      _syncedLocale = locale;
      _syncedTzOffset = tz;
      unawaited(_markWhisperReady(api, userId, deviceId));
    } catch (e) {
      // Left unrecorded on failure, so the next resume retries rather than
      // believing a value the server never received.
      debugPrint('PushManager: setDeviceContext failed: $e');
    }
  }

  String? _whisperReadyFor;

  /// Tells the server this install understands whispers, once per user per
  /// launch: the device row exists by now (the context sync just wrote it).
  /// Not remembered across launches on purpose: the server drops this
  /// account's row when another account signs in on the device, and the row
  /// written on the way back is unmarked, so a stored "done" would leave the
  /// account unpickable for good. The call is one indexed read once marked.
  /// A failure, or a "no row yet" answer, is retried on the next sync.
  Future<void> _markWhisperReady(
      ChatApi api, String userId, String deviceId) async {
    if (_whisperReadyFor == userId) return;
    _whisperReadyFor = userId;
    try {
      if (!await api.markWhisperDeviceReady(deviceId: deviceId)) {
        _whisperReadyFor = null;
      }
    } catch (e) {
      _whisperReadyFor = null;
      debugPrint('PushManager: markDeviceReady failed: $e');
    }
  }

  /// Pull this room's already-delivered notifications out of the shade.
  ///
  /// Called when the user opens/reads a room. The server also fires a silent
  /// dismiss push for the user's *other* devices, but this device doesn't need
  /// to wait for a round trip — and on iOS a silent push wouldn't arrive at
  /// all if the app had been force-quit.
  Future<void> dismissRoomNotifications(String roomId) async {
    if (kIsWeb) return;
    try {
      await _notifChannel.invokeMethod('dismissRoom', {'roomId': roomId});
    } on MissingPluginException {
      // Platform not wired (macOS/Windows/Linux) — nothing to dismiss there.
    } catch (e) {
      debugPrint('dismissRoomNotifications failed: $e');
    }
  }

  /// Remove specific notifications by the identifier the server used as the
  /// collapse id — which is the messageId. Used when a message is deleted.
  Future<void> dismissNotifications(List<String> ids) async {
    if (kIsWeb || ids.isEmpty) return;
    try {
      await _notifChannel.invokeMethod('dismiss', {'ids': ids});
    } on MissingPluginException {
      // Same as above.
    } catch (e) {
      debugPrint('dismissNotifications failed: $e');
    }
  }

  /// The room the app believes is on screen, per the provider app.dart
  /// installed. Kept for callers that want to reason about it in Dart; the
  /// native suppression path uses [setActiveRoom] instead.
  String? get activeRoomId => _activeRoomIdProvider?.call();
}
