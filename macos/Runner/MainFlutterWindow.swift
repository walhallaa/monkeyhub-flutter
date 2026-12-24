import Cocoa
import FlutterMacOS

/// `NSDraggingDestination` is declared here rather than inherited, and that is
/// not a formality: `NSWindow` picks the protocol up from Objective-C, so Swift
/// sees no methods to `override` — writing `override func draggingEntered` does
/// not compile, and leaving the conformance off means AppKit's
/// `respondsToSelector:` check finds nothing and the window silently refuses
/// every drag.
class MainFlutterWindow: NSWindow, NSDraggingDestination {
  /// Receives files dragged onto this window from Finder and every other Mac
  /// app. Registered lazily — see [DropDestination] for why nothing accepts a
  /// drag until Dart says it is listening.
  ///
  /// Held here because the destination has to outlive `awakeFromNib`, and
  /// implemented as forwarding methods below rather than by assigning a
  /// delegate: `NSDraggingDestination` is an informal protocol that AppKit
  /// invokes on the WINDOW itself, so the window is the only object that can
  /// receive it.
  private var dropDestination: DropDestination?

  /// The kernel's memory-pressure source, held for the window's lifetime.
  /// See [EngineMemory].
  private var memoryPressure: DispatchSourceMemoryPressure?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // Floor the CONTENT size (not the frame, which counts the title bar) at
    // the width the side rail + split shell needs — `Breakpoints.split` in
    // lib/theme/layout.dart is 720, and this sits above it with room to
    // spare. A desktop window that could shrink to phone width would swap
    // its whole chrome for the bottom pill mid-drag, which no Mac app does.
    let minContent = NSSize(width: 760, height: 560)
    self.contentMinSize = minContent
    // Come back where the user left it, like every Mac app. The saved frame
    // is read BEFORE the autosave name is set, because setting the name
    // first would immediately write the nib's default frame over it. A frame
    // saved under an older, smaller floor is grown to the new one rather than
    // trusted, so the first launch after this change cannot open in the
    // phone layout.
    let autosaveName = "MonkeyHubMainWindow"
    if self.setFrameUsingName(autosaveName) {
      let content = self.contentRect(forFrameRect: self.frame)
      if content.width < minContent.width || content.height < minContent.height {
        var grown = content
        grown.size.width = max(content.width, minContent.width)
        grown.size.height = max(content.height, minContent.height)
        self.setFrame(self.frameRect(forContentRect: grown), display: true)
      }
    }
    self.setFrameAutosaveName(autosaveName)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // monkeyhub/device — exposes the human-readable Mac name (set in
    // System Settings → General → About → Name). Used by the global
    // "Move call here" pill so sibling devices can render
    // "On Bob's MacBook Pro".
    let deviceChannel = FlutterMethodChannel(
      name: "monkeyhub/device",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    deviceChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "getDisplayName":
        result(Host.current().localizedName)
      case "getDiskSpace":
        // Data and Storage's "uses N% of your free space"; same keys as iOS.
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [
          .volumeAvailableCapacityForImportantUsageKey,
          .volumeTotalCapacityKey,
        ])
        result([
          "free": NSNumber(value: values?.volumeAvailableCapacityForImportantUsage ?? 0),
          "total": NSNumber(value: values?.volumeTotalCapacity ?? 0),
        ])
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // monkeyhub/capture — screen-capture protection (CaptureProtection in
    // lib/privacy/capture_protection.dart). `.none` keeps the window out of
    // screencapture, ⌘⇧3/4/5 and CGWindowList-based recorders. Recorders built
    // on ScreenCaptureKit have not always honoured it, so this is the best
    // macOS offers rather than a guarantee.
    let captureChannel = FlutterMethodChannel(
      name: "monkeyhub/capture",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    captureChannel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "setEnabled":
        let enabled = ((call.arguments as? [String: Any])?["enabled"] as? Bool) ?? false
        self?.sharingType = enabled ? .none : .readOnly
        result(nil)
      case "isCaptured":
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // monkeyhub/launcher_icon — the Dock / ⌘-Tab icon (LauncherIconService).
    // Dart renders the chosen icon (squircle + margin already baked in: an
    // image handed to `applicationIconImage` is NOT masked by the system the
    // way an asset-catalog icon is) and sends the PNG. `nil` restores the
    // bundle icon. It lives only as long as the process: the Dock shows the
    // bundle icon again once the app quits, and the next launch re-applies it.
    // The bundle on disk is never touched (that would break its signature).
    let launcherIconChannel = FlutterMethodChannel(
      name: "monkeyhub/launcher_icon",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    launcherIconChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "supportsAlternateIcons":
        result(true)
      case "setIconImage":
        let args = call.arguments as? [String: Any]
        if let data = (args?["png"] as? FlutterStandardTypedData)?.data {
          guard let image = NSImage(data: data) else {
            result(FlutterError(code: "bad_image", message: "PNG did not decode", details: nil))
            return
          }
          NSApp.applicationIconImage = image
        } else {
          // Assigning nil restores the icon from the bundle.
          NSApp.applicationIconImage = nil
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // monkeyhub/haptics — Flutter's HapticFeedback, played on the Force Touch
    // trackpad. Dart never calls this by name: AppBinding (lib/services/
    // app_binding.dart) reroutes `HapticFeedback.vibrate` here, so every
    // existing call site works unchanged. The argument is Flutter's own
    // `HapticFeedbackType.*` string (nil for plain `vibrate()`). AppKit only
    // has three patterns, so the iOS weights fold onto them: a selection
    // click is a detent (`alignment`), medium and heavy impacts step a level
    // (`levelChange`), and anything else is `generic`. Nothing plays unless a
    // finger is on the trackpad, which is the right outcome for a mouse.
    let hapticsChannel = FlutterMethodChannel(
      name: "monkeyhub/haptics",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    hapticsChannel.setMethodCallHandler { call, result in
      guard call.method == "perform" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let pattern: NSHapticFeedbackManager.FeedbackPattern
      switch call.arguments as? String {
      case "HapticFeedbackType.selectionClick":
        pattern = .alignment
      case "HapticFeedbackType.mediumImpact", "HapticFeedbackType.heavyImpact":
        pattern = .levelChange
      default:
        pattern = .generic
      }
      NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
      result(nil)
    }

    // monkeyhub/badge — the unread/request count, pushed in from
    // `BadgeManager` (lib/push/badge_manager.dart) on every change. Mirrors the
    // iOS app-icon badge (see ios/Runner/AppDelegate.swift).
    //
    // `AppChrome` owns what happens to the number, because on this platform it
    // lands on two surfaces — the Dock tile and the menu-bar item — and they
    // have to show the same thing.
    let badgeChannel = FlutterMethodChannel(
      name: "monkeyhub/badge",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    badgeChannel.setMethodCallHandler { call, result in
      guard call.method == "set" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      let count = (args["count"] as? Int) ?? 0
      DispatchQueue.main.async {
        AppChrome.shared.setUnread(count)
      }
      result(nil)
    }

    // monkeyhub/fileProtection: keeps app-owned stores out of Time Machine /
    // iCloud backups. macOS has no per-file protection class.
    let fileProtectionChannel = FlutterMethodChannel(
      name: "monkeyhub/fileProtection",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    fileProtectionChannel.setMethodCallHandler { call, result in
      guard call.method == "protectDirectory",
            let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .utility).async {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
          DispatchQueue.main.async { result(false) }
          return
        }
        func exclude(_ url: URL) {
          var u = url
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try? u.setResourceValues(values)
        }
        let root = URL(fileURLWithPath: path, isDirectory: true)
        exclude(root)
        if let walker = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
          for case let url as URL in walker { exclude(url) }
        }
        DispatchQueue.main.async { result(true) }
      }
    }

    // monkeyhub/desktop — the settings screen's remote control for the
    // menu-bar item. The preference itself lives in native `UserDefaults`
    // (see `AppChrome.menuBarVisible`) because it has to be readable at launch,
    // before the engine exists; this channel is how the Dart switch reads and
    // writes it rather than keeping a second copy that can drift.
    let desktopChannel = FlutterMethodChannel(
      name: "monkeyhub/desktop",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    desktopChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "getMenuBarVisible":
        DispatchQueue.main.async {
          result(AppChrome.shared.menuBarVisible)
        }
      case "setMenuBarVisible":
        let args = call.arguments as? [String: Any] ?? [:]
        let visible = (args["visible"] as? Bool) ?? true
        DispatchQueue.main.async {
          AppChrome.shared.menuBarVisible = visible
          result(nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // monkeyhub/preview — QuickLook for a received document. A singleton
    // because `QLPreviewPanel` is app-wide and there is exactly one of it.
    DocumentPreview.register(
      with: flutterViewController.engine.binaryMessenger
    )

    // monkeyhub/contacts — names and emails for contact sync.
    ContactsBridge.register(
      with: flutterViewController.engine.binaryMessenger
    )
    // monkeyhub/cutout — lifts a photo's subject out for "make a sticker".
    SubjectCutout.register(
      with: flutterViewController.engine.binaryMessenger
    )

    // monkeyhub/memory — MemoryTrim (lib/services/memory_trim.dart) asks for
    // an engine purge once the window has been hidden a while. The kernel's
    // own memory pressure purges too, and tells Dart the way iOS does
    // (`flutter/system` memoryPressure), which the Mac embedder never does.
    let engine = flutterViewController.engine
    let memoryChannel = FlutterMethodChannel(
      name: "monkeyhub/memory",
      binaryMessenger: engine.binaryMessenger
    )
    memoryChannel.setMethodCallHandler { [weak engine] call, result in
      switch call.method {
      case "purgeEngine":
        result(engine.map { EngineMemory.purge($0) } ?? false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    let pressure = DispatchSource.makeMemoryPressureSource(
      eventMask: [.warning, .critical],
      queue: .main
    )
    pressure.setEventHandler { [weak engine] in
      guard let engine = engine else { return }
      EngineMemory.purge(engine)
      FlutterBasicMessageChannel(
        name: "flutter/system",
        binaryMessenger: engine.binaryMessenger,
        codec: FlutterJSONMessageCodec.sharedInstance()
      ).sendMessage(["type": "memoryPressure"])
    }
    pressure.resume()
    memoryPressure = pressure

    // monkeyhub/map_snapshot — Apple Maps picture for a location bubble.
    MapSnapshot.register(
      with: flutterViewController.engine.binaryMessenger
    )

    // monkeyhub/map_view — interactive Apple Maps platform view.
    MapViewFactory.register(
      with: flutterViewController.registrar(forPlugin: "MonkeyHubMapViewPlugin")
    )

    // monkeyhub/video_shrink — re-encodes a video over the upload cap.
    VideoShrink.register(
      with: flutterViewController.engine.binaryMessenger
    )

    // monkeyhub/installer — Mac App Store vs TestFlight, for the update check.
    InstallerEnvironment.register(
      with: flutterViewController.engine.binaryMessenger
    )

    // monkeyhub/drop — desktop drag-and-drop. Constructed here (it owns its
    // own channel) and reached by the four forwarding methods below.
    dropDestination = DropDestination(
      window: self,
      messenger: flutterViewController.engine.binaryMessenger
    )

    super.awakeFromNib()
  }

  // ─────────────────── NSDraggingDestination, forwarded ───────────────────
  //
  // Every one of these is on the hot path of a live drag: AppKit calls
  // `draggingUpdated` for as long as the pointer is inside the window. They
  // must return synchronously and must not block — see `DropDestination` for
  // how the answer stays in step with Dart without waiting on it.
  //
  // On the WINDOW rather than on a view, because the dragging destination is
  // found by walking down from the view under the cursor and the `FlutterView`
  // registers no dragged types — so nothing inside the engine's hierarchy is
  // ever a candidate. AppKit consults the window when no view accepts.

  func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    return dropDestination?.draggingEntered(sender) ?? []
  }

  func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    return dropDestination?.draggingUpdated(sender) ?? []
  }

  func draggingExited(_ sender: (any NSDraggingInfo)?) {
    dropDestination?.draggingExited(sender)
  }

  func draggingEnded(_ sender: any NSDraggingInfo) {
    dropDestination?.draggingEnded(sender)
  }

  func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    return true
  }

  func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    return dropDestination?.performDragOperation(sender) ?? false
  }

  /// The red close button and ⌘W hide the window instead of closing it.
  ///
  /// Closing would tear down the `FlutterViewController` — and with it the
  /// engine, the Dart isolate and the Convex socket — which on macOS is the
  /// whole delivery path: there is no push on this platform to pick up the
  /// slack (see `MessageAlerts`, lib/push/message_alerts.dart). The window is
  /// therefore never actually closed; ⌘Q is what ends the session.
  ///
  /// Hiding, not minimising, on purpose: a hidden window leaves no window-list
  /// entry to be confused by, and comes back instantly and fully rendered from
  /// the Dock (`AppDelegate.applicationShouldHandleReopen`), the menu-bar item
  /// (`AppChrome.toggleWindow`) or Window ▸ MonkeyHub (⌘0). Flutter reports
  /// `AppLifecycleState.hidden` for it, which is exactly the `away` presence
  /// this state deserves — the person is reachable, just not looking.
  override func performClose(_ sender: Any?) {
    // Full screen has to be left first. Ordering a full-screen window out
    // strands its Space: the display stays on an empty black desktop the user
    // has to swipe out of, with no window left to explain why.
    guard styleMask.contains(.fullScreen) else {
      orderOut(sender)
      return
    }
    var token: NSObjectProtocol?
    token = NotificationCenter.default.addObserver(
      forName: NSWindow.didExitFullScreenNotification,
      object: self,
      queue: .main
    ) { [weak self] _ in
      if let token = token {
        NotificationCenter.default.removeObserver(token)
      }
      self?.orderOut(nil)
    }
    toggleFullScreen(sender)
  }
}

/// The engine purge iOS and Android get from a memory warning, which Flutter's
/// macOS embedder never asks for.
///
/// `Shell::NotifyLowMemoryWarning` runs a Dart GC and drops Impeller's
/// render-target and texture caches: most of the 200 MB of GPU memory a window
/// hidden for hours was measured holding (2026-11-26). Its entry point,
/// `FlutterEngineNotifyLowMemoryWarning`, is in the embedder proc table the Mac
/// `FlutterEngine` keeps privately, and is not exported, so this reads it off
/// the engine. The proc table's layout is the embedder's stable ABI (fields
/// are only ever appended), and every lookup fails closed: a Flutter that
/// renames the ivars or reorders the table makes this a no-op that returns
/// false, never a crash. Re-check after a Flutter upgrade that `purgeEngine` still answers true
/// (the `memory trim` diagnostics line).
enum EngineMemory {
  private typealias NotifyLowMemory = @convention(c) (OpaquePointer?) -> Int32

  /// Byte offset of `NotifyLowMemoryWarning` in the proc table, read from the
  /// ivar's own type encoding (`{?="struct_size"Q"CreateAOTData"^?…}`), which
  /// names every field. Accepted only when every field before it is one
  /// machine word (`Q` or a function pointer `^?`); 256 on Flutter 3.50.
  private static func notifyOffset(_ encoding: String) -> Int? {
    let parts = encoding.split(separator: "\"", omittingEmptySubsequences: false)
    // parts: [`{?=`, name0, type0, name1, type1, …]; the last type ends `}`.
    var field = 0
    var i = 1
    while i + 1 < parts.count {
      let name = parts[i]
      let type = parts[i + 1].hasSuffix("}") ? parts[i + 1].dropLast() : parts[i + 1]
      if name == "NotifyLowMemoryWarning" {
        return type == "^?" ? field * MemoryLayout<UnsafeRawPointer>.size : nil
      }
      guard type == "Q" || type == "^?" else { return nil }
      field += 1
      i += 2
    }
    return nil
  }

  @discardableResult
  static func purge(_ engine: FlutterEngine) -> Bool {
    guard
      let handleIvar = class_getInstanceVariable(FlutterEngine.self, "_engine"),
      let tableIvar = class_getInstanceVariable(FlutterEngine.self, "_embedderAPI"),
      let tableType = ivar_getTypeEncoding(tableIvar),
      let offset = notifyOffset(String(cString: tableType))
    else { return false }
    let base = UnsafeRawPointer(Unmanaged.passUnretained(engine).toOpaque())
    guard
      let handle = base.load(
        fromByteOffset: ivar_getOffset(handleIvar),
        as: OpaquePointer?.self
      )
    else { return false }
    let table = base + ivar_getOffset(tableIvar)
    let word = MemoryLayout<UnsafeRawPointer>.size
    guard
      table.load(as: Int.self) >= offset + word,
      let fn = table.load(fromByteOffset: offset, as: UnsafeRawPointer?.self)
    else { return false }
    // 0 is kSuccess.
    return unsafeBitCast(fn, to: NotifyLowMemory.self)(handle) == 0
  }
}
