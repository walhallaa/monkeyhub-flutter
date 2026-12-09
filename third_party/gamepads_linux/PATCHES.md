# gamepads_linux 0.1.4, vendored

G1 `linux/gamepads_linux_plugin.cc`: the two detached threads (connection
event loop, per-device input thread) and the idle callback that posts to the
platform thread catch every exception, so none can reach std::terminate.
G2 `linux/gamepad.cc`: a /dev/input/jsN with relative axes (a mouse, e.g.
Hyper-V's virtual one on CI runners) is skipped instead of treated as a
gamepad.
Why: the Linux CI smoke test aborted with `terminate called after throwing an
instance of 'char const*'` on a runner that has /dev/input/js0. The plugin
itself contains no `throw`, so the thrower was not found statically; G1 makes
any throw in its threads harmless and G2 keeps non-gamepads out. Unverified on
Linux hardware. Drop this copy once upstream (0.1.4 is latest) fixes it.
