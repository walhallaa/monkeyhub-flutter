import Flutter
import UIKit

/// Attaches the UI scene to the pre-warmed FlutterEngine owned by
/// AppDelegate (created in didFinishLaunchingWithOptions, which also runs
/// on background VoIP launches). Building the window manually — instead of
/// letting the Main storyboard instantiate an implicit-engine
/// FlutterViewController — guarantees the whole app runs on exactly ONE
/// engine, whether the process was started by the user or by a PushKit
/// call while the phone was locked.
class SceneDelegate: FlutterSceneDelegate {
  /// The native Liquid Glass tab bar's bridge. Held for the scene's life;
  /// idle until Dart configures it.
  private var nativeChrome: NativeChrome?
  private var nativeOverlay: NativeOverlay?
  private var fileProtectionChannel: FlutterMethodChannel?
  private var privacyChannel: FlutterMethodChannel?
  /// "Hide content in app switcher". Default on until Dart says otherwise.
  private var hideInSwitcher = true
  private var privacyCover: UIView?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let windowScene = scene as? UIWindowScene,
       let appDelegate = UIApplication.shared.delegate as? AppDelegate,
       let engine = appDelegate.flutterEngine {
      let flutterViewController = FlutterViewController(
        engine: engine,
        nibName: nil,
        bundle: nil
      )
      let window = UIWindow(windowScene: windowScene)
      window.rootViewController = flutterViewController
      nativeChrome = NativeChrome(
        messenger: engine.binaryMessenger,
        hostController: flutterViewController
      )
      // The Liquid Glass kit's real controls, above the Flutter view. See
      // NativeControls.swift.
      nativeOverlay = NativeOverlay(
        messenger: engine.binaryMessenger,
        hostController: flutterViewController
      )
      self.window = window
      installPrivacyChannels(messenger: engine.binaryMessenger)
      window.makeKeyAndVisible()
      CaptureGuard.shared.install(in: window)
    }
    // Window is set BEFORE super so Flutter's automatic scene-event
    // registration finds the FlutterViewController in the hierarchy.
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }

  // MARK: Privacy

  private func installPrivacyChannels(messenger: FlutterBinaryMessenger) {
    let files = FlutterMethodChannel(
      name: "monkeyhub/fileProtection", binaryMessenger: messenger)
    files.setMethodCallHandler { call, result in
      guard call.method == "protectDirectory",
            let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .utility).async {
        let ok = SceneDelegate.protectDirectory(path)
        DispatchQueue.main.async { result(ok) }
      }
    }
    fileProtectionChannel = files

    let privacy = FlutterMethodChannel(
      name: "monkeyhub/privacy", binaryMessenger: messenger)
    privacy.setMethodCallHandler { [weak self] call, result in
      if call.method == "setHideInSwitcher" {
        self?.hideInSwitcher = (call.arguments as? Bool) ?? true
        if self?.hideInSwitcher == false { self?.removePrivacyCover() }
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    privacyChannel = privacy
  }

  /// Excludes [path] from backups and sets the protection class on it and
  /// the files already inside. Safe to call repeatedly; creates nothing.
  private static func protectDirectory(_ path: String) -> Bool {
    let fm = FileManager.default
    var isDir: ObjCBool = false
    guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
      return false
    }
    let attrs: [FileAttributeKey: Any] = [
      .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication
    ]
    func protect(_ url: URL) {
      var u = url
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try? u.setResourceValues(values)
      try? fm.setAttributes(attrs, ofItemAtPath: url.path)
    }
    let root = URL(fileURLWithPath: path, isDirectory: true)
    protect(root)
    if let walker = fm.enumerator(at: root, includingPropertiesForKeys: nil) {
      for case let url as URL in walker { protect(url) }
    }
    return true
  }

  override func sceneWillResignActive(_ scene: UIScene) {
    if hideInSwitcher, let window = window {
      if privacyCover == nil {
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
        blur.frame = window.bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        blur.isUserInteractionEnabled = false
        window.addSubview(blur)
        privacyCover = blur
      }
    }
    super.sceneWillResignActive(scene)
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    removePrivacyCover()
    super.sceneDidBecomeActive(scene)
  }

  private func removePrivacyCover() {
    privacyCover?.removeFromSuperview()
    privacyCover = nil
  }
}

/// Screenshot, recording and mirroring protection for the whole window.
///
/// iOS has no FLAG_SECURE, and Apple offers no API for this. What it does
/// have is the secure text field: while `isSecureTextEntry` is on, the
/// system leaves that field's internal canvas out of every capture. So the
/// window's layer is moved into that canvas ONCE, when the window first
/// appears, and from then on protection is just the flag. Turning it on or
/// off later never touches the layer tree; re-parenting at runtime is what
/// flashes black.
///
/// Only layers move, never views, so hit testing, the native tab bar and
/// platform views behave exactly as before, and all of them sit inside the
/// window layer and are covered. The keyboard is a separate system window
/// and is not.
///
/// If a future iOS reshapes the field so there is no canvas to borrow,
/// [install] quietly does nothing and `CaptureShield`'s recording overlay
/// is what remains.
final class CaptureGuard {
  static let shared = CaptureGuard()

  private let field = WindowSizedSecureField()
  private(set) var installed = false
  private var wanted = false

  func install(in window: UIWindow) {
    guard !installed, let host = window.layer.superlayer else { return }
    field.isSecureTextEntry = false
    field.isUserInteractionEnabled = false
    // Window-sized, not 0x0. The window's layer ends up inside this field's
    // canvas, and iOS 27 hit-tests touches through the layer tree: under a
    // 0x0 field every touch missed the app, while hover and scroll (which
    // skip that test) still arrived (2026-11-18, iOS 27.2 simulator).
    field.frame = window.bounds
    field.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.insertSubview(field, at: 0)
    guard let canvas = Self.canvas(of: field) else {
      field.removeFromSuperview()
      return
    }
    host.addSublayer(field.layer)
    canvas.addSublayer(window.layer)
    field.canvas = canvas
    field.setNeedsLayout()
    installed = true
    field.isSecureTextEntry = wanted
  }

  func setEnabled(_ enabled: Bool) {
    wanted = enabled
    if !installed, let window = Self.window() { install(in: window) }
    if installed { field.isSecureTextEntry = enabled }
  }

  /// The secure field's drawing canvas: `_UITextLayoutCanvasView` today,
  /// `_UITextFieldCanvasView` before iOS 17. Matched loosely by name first,
  /// then by the position each generation put it in.
  private static func canvas(of field: UITextField) -> CALayer? {
    field.layoutIfNeeded()
    let layers = field.layer.sublayers ?? []
    if let named = layers.first(where: {
      guard let view = $0.delegate as? UIView else { return false }
      return String(describing: type(of: view)).contains("Canvas")
    }) {
      return named
    }
    if #available(iOS 17.0, *) { return layers.last }
    return layers.first
  }

  private static func window() -> UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
  }
}

/// The secure field CaptureGuard borrows. Keeps its canvas layer at its own
/// full size: the field's text layout sizes the canvas to the (empty) text,
/// which would shrink the touch target back to nothing on the next layout.
final class WindowSizedSecureField: UITextField {
  weak var canvas: CALayer?

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let canvas else { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    canvas.frame = bounds
    CATransaction.commit()
  }
}
