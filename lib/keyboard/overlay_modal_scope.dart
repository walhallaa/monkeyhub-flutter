import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../ui/native/native_control.dart';

/// Gives a raw [OverlayEntry] the two things a real route would have supplied
/// for free: Esc-to-dismiss, and a focus scope Tab can't walk out of.
///
/// Several surfaces in this app insert straight into `Overlay.of(context,
/// rootOverlay: true)` rather than pushing a route, because they anchor to a
/// widget's rect and run their own entrance animation. The cost is that they
/// get no `ModalRoute`: Esc does nothing, and because there's no `FocusScope`
/// either, Tab traversal walks straight through the scrim into the widgets
/// underneath — which are supposed to be blocked.
///
/// Wrap this INSIDE the overlay's own `State.build`, not around the
/// `OverlayEntry` builder, and pass the same animated close the scrim tap uses
/// so Esc gets the identical exit transition and the same re-entrancy guard.
///
/// It is also the overlay's [NativeLayer], and blocks touches on the native
/// controls under it (a native view is above every Flutter pixel, so a tap
/// meant to close the menu otherwise pressed the native header button under
/// it). What the overlay paints still has to cover them: [BlurScrim] covers
/// the whole screen, a popover card wraps itself in a [NativeOccluder].
class OverlayModalScope extends StatefulWidget {
  const OverlayModalScope({
    super.key,
    required this.onDismiss,
    required this.child,
    this.restoreFocus = true,
  });

  final VoidCallback onDismiss;
  final Widget child;

  /// Whether dismissing hands focus back to whatever held it when the overlay
  /// opened. Set false when the overlay contains its own text field: the node
  /// we'd restore to is typically the host screen's composer, so restoring it
  /// pops the soft keyboard back up the instant the overlay closes.
  final bool restoreFocus;

  @override
  State<OverlayModalScope> createState() => _OverlayModalScopeState();
}

class _OverlayModalScopeState extends State<OverlayModalScope> {
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'OverlayModalScope');
  FocusNode? _restoreTo;

  @override
  void initState() {
    super.initState();
    // Remember where focus was — usually the composer — so dismissing puts the
    // user back where they started rather than nowhere.
    _restoreTo = FocusManager.instance.primaryFocus;
    // Overlay entries build outside the normal route lifecycle, so autofocus
    // alone isn't dependable. A FocusScopeNode can hold primary focus itself,
    // which is what routes Esc here even when the overlay's contents are all
    // non-focusable GestureDetectors.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scope.requestFocus();
    });
  }

  @override
  void dispose() {
    final restore = widget.restoreFocus ? _restoreTo : null;
    _scope.dispose();
    if (restore != null && restore.context != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (restore.context != null) restore.requestFocus();
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FocusScope(
      node: _scope,
      autofocus: true,
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                widget.onDismiss();
                return null;
              },
            ),
          },
          child: NativeLayer(
            child: NativeScrim(
              alpha: 0,
              blocksTouches: true,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
