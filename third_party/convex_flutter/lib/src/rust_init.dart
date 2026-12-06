// monkeyhub patch: one public, idempotent entry for loading the native library.
// `RustLib.instance` is @internal, and both the Convex client and the E2EE facade
// (lib/e2ee/e2ee.dart) need to init the process-wide FFI layer exactly once.
import 'rust/frb_generated.dart';

Future<void> ensureRustLibInitialized() async {
  if (RustLib.instance.initialized) return;
  try {
    await RustLib.init();
  } catch (_) {
    // Lost a race with the other caller; fine if the library is up now.
    if (!RustLib.instance.initialized) rethrow;
  }
}
