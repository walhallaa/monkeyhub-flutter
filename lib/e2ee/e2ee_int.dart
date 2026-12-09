import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show PlatformInt64, PlatformInt64Util;

/// flutter_rust_bridge's 64-bit integers are `int` on native platforms and
/// `BigInt` on web. These two keep the E2EE code compiling for both (E2EE
/// itself never runs on web: `E2ee.isSupported` is false there).
PlatformInt64 p64(int v) => PlatformInt64Util.from(v);
int i64(PlatformInt64 v) => v.toInt();
