library;

export 'src/rust/lib.dart';
export 'src/rust/frb_generated.dart' show RustLib;
// monkeyhub patch: E2EE bridge (rust/src/api_e2ee.rs). Only lib/e2ee/e2ee.dart uses it.
export 'src/rust/api_e2ee.dart';
export 'src/rust_init.dart' show ensureRustLibInitialized;
export 'src/convex_client.dart'
    show ConvexClient, AuthHandleWrapper, TokenFetcher, AuthStateCallback;
export 'src/convex_config.dart' show ConvexConfig;
export 'src/connection_status.dart' show ConnectionStatus;
export 'src/app_lifecycle_event.dart' show AppLifecycleEvent;
