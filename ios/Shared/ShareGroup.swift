import CryptoKit
import Foundation
import Security

/// The one place the app and its Share Extension agree.
///
/// Compiled into BOTH targets (see `tool/setup_ios_share_extension.rb`) rather
/// than duplicated, because every constant here is one half of a handshake
/// between two separately-signed binaries — and the failure mode of a
/// disagreement is silence, not an error. A container path that does not match
/// is an empty directory; a URL scheme that does not match is a share sheet
/// that dismisses and does nothing.
enum ShareGroup {

  /// The App Group both binaries read and write.
  ///
  /// **This is a provisioning fact, not just a string.** It has to be enabled
  /// on BOTH App IDs in the Apple Developer portal — the app's and the
  /// extension's — and listed in both `.entitlements` files. If it is missing
  /// from either, `containerURL` returns nil at runtime and no error is raised
  /// anywhere. See SHARE_SHEET.md.
  static let identifier = "group.com.walhallaa.monkeyhub"

  /// Where the extension stages what it was handed. One sub-directory per
  /// share, named with a UUID, so a second share arriving while the first is
  /// still being placed cannot overwrite it.
  static let inboxName = "SharedInbox"

  /// The JSON the extension writes last, and the app looks for first.
  ///
  /// Written AFTER the attachments and by an atomic move, so its presence is
  /// what makes a directory ready — the app can never find a manifest that
  /// describes files which are still being copied.
  static let manifestName = "payload.json"

  /// What the app leaves behind so the extension can send WITHOUT the app.
  ///
  /// The deployment URL, the signed-in user id, and the same recent-chat list
  /// the share sheet's top row is built from. Refreshed by the app whenever
  /// that list changes and deleted on sign-out.
  ///
  /// This is the whole reason the extension needs no Flutter engine, no Convex
  /// client and no login of its own: `messages:send` takes the user id as an
  /// ordinary argument, so with these three facts a plain `URLSession` can do
  /// the entire job. See `ConvexHTTP.swift`.
  static let sessionName = "session.json"

  static var sessionURL: URL? {
    containerURL?.appendingPathComponent(sessionName)
  }

  /// Wakes the app. Shares the invite link's scheme (already registered on
  /// every platform) with a path the invite parser explicitly refuses —
  /// `kSharePathSegment` in lib/invites/invite_link.dart, which is the other
  /// half of this constant.
  static let hostURL = URL(string: "monkeyhub://share/open")!

  /// Mirrors `kMaxFileUploadBytes` (lib/media/file_meta.dart) and
  /// `ShareIntake.MAX_UPLOAD_BYTES` on Android.
  ///
  /// Enforced here so the extension does not spend its (small) memory and time
  /// budget copying a two-gigabyte video the composer would refuse anyway.
  static let maxUploadBytes: Int64 = 20 * 1024 * 1024

  /// Mirrors `kMaxMediaIntakeBytes` (lib/media/file_meta.dart) and
  /// `ShareIntake.MAX_MEDIA_INTAKE_BYTES` on Android: the cap for a photo or
  /// video, which is compressed down to [maxUploadBytes] before it goes. Past
  /// it the copy alone outlasts anyone's patience for a clip too long to fit
  /// at any quality.
  static let maxMediaIntakeBytes: Int64 = 500 * 1024 * 1024

  /// Which cap applies to [mimeType]. Mirrors `intakeCapFor` in Dart.
  static func intakeCap(for mimeType: String) -> Int64 {
    mimeType.hasPrefix("image/") || mimeType.hasPrefix("video/")
      ? maxMediaIntakeBytes
      : maxUploadBytes
  }

  /// Where the Notification Service Extension parks an arriving chat message
  /// for the app to pick up — one file per message, named by its id.
  ///
  /// A second, unrelated inbox alongside [inboxName], and deliberately so: that
  /// one carries shares INTO the app and is a multi-file staging area with a
  /// manifest; this one carries a single small JSON per message and is read and
  /// emptied in one pass.
  ///
  /// One file per message rather than one appended log, because iOS can run
  /// several extension instances at once for a burst and a read-modify-write
  /// would race itself. Naming by message id makes a repeat delivery idempotent
  /// for free.
  static let pushInboxName = "PushInbox"

  /// Ceiling on parked files, oldest dropped first — a device that never opens
  /// the app again must not accumulate these forever.
  static let pushInboxMax = 100

  static var containerURL: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
  }

  /// Keeps a directory out of iCloud / iTunes backups and, on iOS, sets the
  /// protection class to "until first unlock" (the NSE writes after first
  /// unlock, so a stricter class would drop pushes). Best-effort.
  static func hardenDirectory(_ url: URL) {
    var u = url
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? u.setResourceValues(values)
    #if os(iOS)
    try? FileManager.default.setAttributes(
      [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
      ofItemAtPath: url.path
    )
    #endif
  }

  /// The push inbox, created if it does not exist. Nil only when the App Group
  /// is missing from this binary's entitlements or its provisioning profile.
  static func pushInboxURL(create: Bool = false) -> URL? {
    guard let container = containerURL else { return nil }
    let url = container.appendingPathComponent(pushInboxName, isDirectory: true)
    if create {
      try? FileManager.default.createDirectory(
        at: url, withIntermediateDirectories: true
      )
      hardenDirectory(url)
    }
    return url
  }

  /// Park one push's own `data` map, verbatim.
  ///
  /// The RAW map and nothing else: this side does not know what a message is,
  /// and should not — `ChatRepository.takePushedMessages` owns that, in one
  /// language. Best-effort in the strongest sense, since the caller is on its
  /// way to showing a notification and nothing here may prevent or delay that.
  static func stagePush(_ data: [String: String]) {
    guard let messageId = data["messageId"], !messageId.isEmpty else { return }
    guard let dir = pushInboxURL(create: true) else {
      NSLog("[push] no App Group container — is \(identifier) provisioned on this target?")
      return
    }
    let fm = FileManager.default
    if let existing = try? fm.contentsOfDirectory(
      at: dir, includingPropertiesForKeys: [.contentModificationDateKey]
    ), existing.count >= pushInboxMax {
      let oldest = existing.sorted {
        let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?
          .contentModificationDate ?? .distantPast
        let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]))?
          .contentModificationDate ?? .distantPast
        return a < b
      }
      for url in oldest.prefix(existing.count - pushInboxMax + 1) {
        try? fm.removeItem(at: url)
      }
    }
    guard let json = try? JSONSerialization.data(withJSONObject: data) else { return }
    try? json.write(
      to: dir.appendingPathComponent("\(messageId).json"), options: .atomic
    )
  }

  /// Hand the app everything parked since it last asked, and empty the inbox.
  ///
  /// Destructive: a stub stands in for a round trip that is about to happen,
  /// not for the transcript. If the process dies before the live data lands,
  /// these should die with it rather than come back on the next launch as
  /// something indistinguishable from server truth.
  static func takePushInbox() -> [[String: String]] {
    guard let dir = pushInboxURL() else { return [] }
    let fm = FileManager.default
    guard let files = try? fm.contentsOfDirectory(
      at: dir, includingPropertiesForKeys: [.contentModificationDateKey]
    ) else { return [] }
    let ordered = files.sorted {
      let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate ?? .distantPast
      let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate ?? .distantPast
      return a < b
    }
    var out: [[String: String]] = []
    for url in ordered {
      if let data = try? Data(contentsOf: url),
         let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        out.append(obj.compactMapValues { "\($0)" })
      }
      try? fm.removeItem(at: url)
    }
    return out
  }

  /// Empty the push inbox without handing it to anyone.
  ///
  /// For a sign-out. The inbox can only ever hold pushes addressed to the
  /// session that was live when they arrived, which is the whole of the
  /// account-safety story — no recipient id has to travel in the payload,
  /// because ending the session empties the box.
  static func clearPushInbox() {
    guard let dir = pushInboxURL() else { return }
    try? FileManager.default.removeItem(at: dir)
  }

  /// The inbox, created if it does not exist. Nil only when the App Group is
  /// missing from this binary's entitlements or its provisioning profile.
  static func inboxURL(create: Bool = false) -> URL? {
    guard let container = containerURL else { return nil }
    let url = container.appendingPathComponent(inboxName, isDirectory: true)
    if create {
      try? FileManager.default.createDirectory(
        at: url, withIntermediateDirectories: true
      )
      hardenDirectory(url)
    }
    return url
  }
}

/// Whether a chat message should make a sound, per room — the same rule with
/// the same two numbers as lib/push/alert_burst.dart (desktop) and
/// ChatNotifications.kt (Android); keep them in step.
///
/// A message within `gap` of the room's previous one is the same burst and
/// arrives quietly; however long a burst runs, it alerts again after
/// `reminder`; a mention always alerts.
///
/// Kept in the App Group's defaults because every push may be a fresh
/// extension process, so nothing in memory survives from one to the next.
///
/// Here rather than in NotificationService.swift because the APP has to be
/// able to end a burst too ([forget]). The extension runs for every push,
/// including the ones `willPresent` then swallows because the room is on
/// screen, so counting alone it took a live conversation for one long burst:
/// you put the phone down mid-chat and the next replies all landed silent,
/// with no banner, because the lines you had just read on screen were still
/// "the room's previous one". Android never had this: its suppression
/// returns before it reaches the burst rule.
enum AlertBurst {
  static let gap: TimeInterval = 45
  static let reminder: TimeInterval = 180
  private static let key = "mh.alertBurst"

  private static let lock = NSLock()

  /// Ends [roomId]'s burst, so its next push alerts. Called by the app when
  /// the person has seen the room: a push it hid because the room was on
  /// screen, or the room being read. Neither is a line that went unheard,
  /// and a burst is a run of lines that did.
  static func forget(roomId: String) {
    lock.lock()
    defer { lock.unlock() }
    let defaults = UserDefaults(suiteName: ShareGroup.identifier) ?? .standard
    guard var rooms = defaults.dictionary(forKey: key) as? [String: [Double]],
          rooms.removeValue(forKey: roomId) != nil
    else { return }
    defaults.set(rooms, forKey: key)
  }

  static func shouldAlert(roomId: String, mention: Bool, now: Date = Date()) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    let defaults = UserDefaults(suiteName: ShareGroup.identifier) ?? .standard
    var rooms = defaults.dictionary(forKey: key) as? [String: [Double]] ?? [:]
    let t = now.timeIntervalSince1970
    // Rooms quiet for longer than the reminder can only alert next time, so
    // forgetting them changes nothing and keeps this from growing per room.
    rooms = rooms.filter { t - ($0.value.first ?? 0) < reminder }
    let prev = rooms[roomId]
    let alert: Bool
    if let prev, prev.count == 2, !mention,
       t - prev[0] < gap, t - prev[1] < reminder {
      alert = false
      rooms[roomId] = [t, prev[1]]
    } else {
      alert = true
      rooms[roomId] = [t, t]
    }
    defaults.set(rooms, forKey: key)
    return alert
  }
}

// MARK: - Sealed push (docs/design/e2ee.html §10.1b)

/// The device's push key and the envelope opener. Lives in this file only
/// because ShareGroup.swift is already compiled into the app, the Notification
/// Service Extension and the Share Extension on BOTH iOS and macOS, and the
/// project file is not touched for a new source.
///
/// The key is a 32-byte secret made by Dart and handed over once through the
/// `monkeyhub/pushKey` channel. It sits in the keychain as a generic password
/// (service `mh.pushKey`, account `v1`, AfterFirstUnlockThisDeviceOnly) in a
/// SHARED access group so the extension can open a push while the app is dead.
///
/// Wire format v1: `e = base64(nonce12 ‖ ciphertext ‖ tag16)`, AES-256-GCM,
/// AAD = "mh-push-v1", plaintext = JSON `{"v":1,"t","s","b","d":{...}}`.
/// `AES.GCM.SealedBox(combined:)` takes exactly that layout.
enum PushKey {
  static let service = "mh.pushKey"
  static let account = "v1"
  /// Appended to the team prefix: `$(AppIdentifierPrefix)com.walhallaa.monkeyhub.shared`.
  static let sharedGroupSuffix = "com.walhallaa.monkeyhub.shared"
  static let aad = Data("mh-push-v1".utf8)

  /// The decrypted envelope.
  struct Opened {
    let title: String?
    let subtitle: String?
    let body: String?
    let data: [String: Any]
  }

  /// `kSecAttrAccessGroup` wants the literal `TEAMID.group`, and the team
  /// prefix is only known at build time through `$(AppIdentifierPrefix)`. So
  /// ask the keychain: an item added with no group lands in the process's
  /// default group (the first `keychain-access-groups` entry, which is the
  /// target's own `TEAMID.bundleid`), and its prefix is the team id.
  fileprivate static let resolvedGroup: String? = {
    var base: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "mh.pushKey.probe",
      kSecAttrAccount as String: "probe",
    ]
    #if os(macOS)
    base[kSecUseDataProtectionKeychain as String] = true
    #endif
    var query = base
    query[kSecReturnAttributes as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    var status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound {
      var add = base
      add[kSecValueData as String] = Data([0])
      add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      add[kSecReturnAttributes as String] = true
      result = nil
      status = SecItemAdd(add as CFDictionary, &result)
    }
    guard status == errSecSuccess,
          let attrs = result as? [String: Any],
          let group = attrs[kSecAttrAccessGroup as String] as? String,
          let dot = group.firstIndex(of: "."), dot != group.startIndex
    else { return nil }
    return String(group[..<dot]) + "." + sharedGroupSuffix
  }()

  private static func query(_ group: String) -> [String: Any] {
    var q: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecAttrAccessGroup as String: group,
    ]
    #if os(macOS)
    q[kSecUseDataProtectionKeychain as String] = true
    #endif
    return q
  }

  /// Stores (replaces) the 32-byte key. False when the keychain refused.
  @discardableResult
  static func store(_ key: Data) -> Bool {
    guard key.count == 32, let group = resolvedGroup else { return false }
    SecItemDelete(query(group) as CFDictionary)
    var add = query(group)
    add[kSecValueData as String] = key
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
  }

  /// Forgets the key (sign-out).
  static func clear() {
    guard let group = resolvedGroup else { return }
    SecItemDelete(query(group) as CFDictionary)
  }

  /// The stored key, or nil when this device has none (or the keychain is
  /// still locked before first unlock).
  static func load() -> SymmetricKey? {
    guard let group = resolvedGroup else { return nil }
    var q = query(group)
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
          let data = result as? Data, data.count == 32
    else { return nil }
    return SymmetricKey(data: data)
  }

  /// Opens an `e` value with the stored key. Nil on any failure: no key, bad
  /// base64, short input, tag mismatch, malformed JSON.
  static func open(_ envelope: String) -> Opened? {
    guard let key = load() else { return nil }
    return open(envelope, key: key)
  }

  static func open(_ envelope: String, key: SymmetricKey) -> Opened? {
    guard let raw = Data(base64Encoded: envelope),
          raw.count >= 12 + 16,
          let box = try? AES.GCM.SealedBox(combined: raw),
          let plain = try? AES.GCM.open(box, using: key, authenticating: aad),
          let json = try? JSONSerialization.jsonObject(with: plain) as? [String: Any]
    else { return nil }
    return Opened(
      title: json["t"] as? String,
      subtitle: json["s"] as? String,
      body: json["b"] as? String,
      data: json["d"] as? [String: Any] ?? [:]
    )
  }

  /// hex(HMAC-SHA256(key, message)) – the server derives thread-id and
  /// collapse-id this way; kept here for tests and cross-checks.
  static func hmacHex(_ key: SymmetricKey, _ message: String) -> String {
    let mac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: key)
    return mac.map { String(format: "%02x", $0) }.joined()
  }

  /// Notification identifiers to try when removing by id. A sealed push's
  /// `apns-collapse-id` (which iOS uses as the request identifier) is
  /// `hex(HMAC(key, "collapse:" + id))[0:32]`, so each raw id is returned
  /// together with its sealed form. Without a key only the raw ids come back.
  static func identifiers(for ids: [String]) -> [String] {
    guard !ids.isEmpty, let key = load() else { return ids }
    return ids + ids.map { String(hmacHex(key, "collapse:" + $0).prefix(32)) }
  }
}


// MARK: - E2EE keystore key and notification decrypt

/// The 32-byte key of the E2EE keystore (`<App Group>/e2ee/keystore.sqlite`),
/// kept where the notification extension can read it while the app is dead.
///
/// Dart (`lib/e2ee/e2ee.dart`) owns the key in flutter_secure_storage under the
/// app's OWN keychain access group, which an extension cannot read, so it hands
/// a copy over the `monkeyhub/e2eeKey` channel on every open, exactly like
/// `PushKey`: generic password, service `mh.e2eeKey`, account `v1`, the SAME
/// shared access group as PushKey, AfterFirstUnlockThisDeviceOnly. Nothing about
/// the Dart storage changes, so there is no migration; the copy appears on the
/// next launch after this build is installed (until then pushes keep the
/// generic text).
enum E2eeKey {
  static let service = "mh.e2eeKey"
  static let account = "v1"

  private static func query(_ group: String) -> [String: Any] {
    var q: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecAttrAccessGroup as String: group,
    ]
    #if os(macOS)
    q[kSecUseDataProtectionKeychain as String] = true
    #endif
    return q
  }

  @discardableResult
  static func store(_ key: Data) -> Bool {
    guard key.count == 32, let group = PushKey.resolvedGroup else { return false }
    SecItemDelete(query(group) as CFDictionary)
    var add = query(group)
    add[kSecValueData as String] = key
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
  }

  static func clear() {
    guard let group = PushKey.resolvedGroup else { return }
    SecItemDelete(query(group) as CFDictionary)
  }

  static func load() -> Data? {
    guard let group = PushKey.resolvedGroup else { return nil }
    var q = query(group)
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
          let data = result as? Data, data.count == 32
    else { return nil }
    return data
  }
}

/// Decrypts ONE E2EE message in the notification extension through the Rust
/// C ABI in `third_party/convex_flutter/rust/src/nse_ffi.rs`.
///
/// The decrypt consumes the MLS message key, so the Rust side parks the
/// plaintext in the encrypted keystore in the same transaction and the app
/// imports it (`lib/e2ee/e2ee_nse_stage.dart`); the app never decrypts this
/// message again. Any failure returns nil and the caller keeps the generic
/// banner: nothing here may cost the notification.
///
/// Linking: the symbols are looked up at RUN time (`dlsym`), never linked by
/// name. This file is compiled into the app, the share extension and the
/// notification extension, and only the last needs the Rust library; a direct
/// reference would fail to link every target that lacks it. Where the symbols
/// are absent [decrypt] returns nil and the banner stays generic. To enable it
/// in the NSE, link `libconvex_flutter.a` into that target and keep the two
/// symbols with `-Wl,-u,_mh_nse_decrypt -Wl,-u,_mh_nse_free` (dead stripping
/// would otherwise drop them, since nothing references them by name).
enum E2eeNse {
  private typealias DecryptFn = @convention(c) (
    UnsafePointer<CChar>?,
    UnsafePointer<UInt8>?, Int,
    UnsafePointer<UInt8>?, Int,
    UnsafePointer<UInt8>?, Int,
    UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>?,
    UnsafeMutablePointer<Int>?
  ) -> Int32
  private typealias FreeFn = @convention(c) (UnsafeMutablePointer<UInt8>?, Int) -> Void

  // RTLD_DEFAULT is ((void *)-2) on Apple platforms.
  private static let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)

  /// The Rust decryptor lives in the app's own `convex_flutter.framework`. The
  /// app process already has it loaded (RTLD_DEFAULT finds it). An extension
  /// does not link it, so it opens the app's embedded copy at runtime: the
  /// appex sits in `<App>/PlugIns/` on iOS and `Contents/PlugIns/` on macOS, so
  /// two levels up then `Frameworks/` is the app's framework folder on both.
  /// The framework links only system libraries (no Flutter engine), so the
  /// extension maps the decryptor and nothing else. Same team signature, so
  /// library validation accepts it. No build-setting or pod change needed.
  private static let handle: UnsafeMutableRawPointer? = {
    if dlsym(rtldDefault, "mh_nse_decrypt") != nil { return rtldDefault }
    let lib = Bundle.main.bundleURL
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .appendingPathComponent("Frameworks/convex_flutter.framework/convex_flutter")
    return dlopen(lib.path, RTLD_NOW | RTLD_LOCAL)
  }()

  private static let decryptFn: DecryptFn? = {
    guard let handle, let sym = dlsym(handle, "mh_nse_decrypt") else { return nil }
    return unsafeBitCast(sym, to: DecryptFn.self)
  }()

  private static let freeFn: FreeFn? = {
    guard let handle, let sym = dlsym(handle, "mh_nse_free") else { return nil }
    return unsafeBitCast(sym, to: FreeFn.self)
  }()

  /// Whether this process carries the Rust decryptor at all.
  static var isAvailable: Bool { decryptFn != nil && freeFn != nil }

  /// Where the keystore lives: the App Group container, same as Dart.
  static var keystoreURL: URL? {
    ShareGroup.containerURL?
      .appendingPathComponent("e2ee", isDirectory: true)
      .appendingPathComponent("keystore.sqlite")
  }

  struct Message {
    let senderUserId: String
    let plaintext: Data
  }

  /// `mlsGroupId` is the Convex `mlsGroups` id the push carries; Rust maps it to
  /// the MLS group via the keystore's `app.group.<id>` entry. `ct` is base64.
  static func decrypt(mlsGroupId: String, ct: String) -> Message? {
    guard let decryptFn, let freeFn,
          let url = keystoreURL,
          FileManager.default.fileExists(atPath: url.path),
          let key = E2eeKey.load(),
          let gid = Optional(Data(mlsGroupId.utf8)), !gid.isEmpty,
          let ctData = Data(base64Encoded: ct), !ctData.isEmpty
    else { return nil }
    var out: UnsafeMutablePointer<UInt8>?
    var outLen = 0
    let rc: Int32 = url.path.withCString { path in
      key.withUnsafeBytes { k in
        gid.withUnsafeBytes { g in
          ctData.withUnsafeBytes { c in
            decryptFn(
              path,
              k.bindMemory(to: UInt8.self).baseAddress, key.count,
              g.bindMemory(to: UInt8.self).baseAddress, gid.count,
              c.bindMemory(to: UInt8.self).baseAddress, ctData.count,
              &out, &outLen
            )
          }
        }
      }
    }
    guard rc == 0, let out, outLen >= 4 else { return nil }
    defer { freeFn(out, outLen) }
    let buf = UnsafeBufferPointer(start: out, count: outLen)
    let slen = Int(buf[0]) << 24 | Int(buf[1]) << 16 | Int(buf[2]) << 8 | Int(buf[3])
    guard 4 + slen <= outLen,
          let sender = String(bytes: buf[4..<(4 + slen)], encoding: .utf8)
    else { return nil }
    return Message(senderUserId: sender, plaintext: Data(buf[(4 + slen)...]))
  }

  /// The ciphertext row behind a push that carried `fetch: "1"`: posts the
  /// sealed proof (`fetchUrl`/`fetchUser`/`fetchSig`, receiptToken.ts) with the
  /// push's `messageId` to `/e2ee/fetch` and returns the base64 `ct` and the
  /// `mlsGroupId`. Blocks the calling thread for at most [timeout] seconds (the
  /// extension is already on a background queue); nil on any failure, and the
  /// banner then keeps the generic text.
  static func fetchRow(_ info: [AnyHashable: Any], timeout: TimeInterval = 6) -> (ct: String, mlsGroupId: String)? {
    guard let raw = info["fetchUrl"] as? String, let url = URL(string: raw),
          url.scheme == "https",
          let messageId = info["messageId"] as? String,
          let userId = info["fetchUser"] as? String,
          let sig = info["fetchSig"] as? String,
          let body = try? JSONSerialization.data(withJSONObject: [
            "messageId": messageId, "userId": userId, "sig": sig,
          ])
    else { return nil }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.timeoutInterval = timeout
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = body
    let done = DispatchSemaphore(value: 0)
    var result: (String, String)?
    let task = URLSession.shared.dataTask(with: request) { data, response, _ in
      defer { done.signal() }
      guard let http = response as? HTTPURLResponse, http.statusCode == 200,
            let data,
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let ct = json["ct"] as? String, !ct.isEmpty,
            let gid = json["mlsGroupId"] as? String, !gid.isEmpty
      else { return }
      result = (ct, gid)
    }
    task.resume()
    if done.wait(timeout: .now() + timeout + 1) == .timedOut {
      task.cancel()
      return nil
    }
    return result
  }

  /// The text of a decrypted payload (`{"v":1,"t":text,...}`), or nil when it
  /// has none worth showing (a bare attachment): the banner then keeps the
  /// generic line rather than an empty one.
  static func text(of plaintext: Data) -> String? {
    guard let json = try? JSONSerialization.jsonObject(with: plaintext) as? [String: Any],
          let t = json["t"] as? String
    else { return nil }
    let trimmed = t.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }
}
