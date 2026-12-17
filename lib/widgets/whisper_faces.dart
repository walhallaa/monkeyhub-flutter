import 'package:flutter/widgets.dart';

import '../backend/chat_api.dart';
import '../models/chat_user.dart';
import '../theme/motion.dart';
import '../theme/theme_scope.dart';
import 'user_avatar.dart';

/// The overlapped stack of faces the whisper lane shows: up to [max] avatars,
/// then a "+N" disc. On first build the faces pop in 40ms apart; under Reduce
/// Motion they are simply there. Purely geometry (scale), no blur, no fade of
/// anything glass.
class WhisperFaces extends StatefulWidget {
  const WhisperFaces({
    super.key,
    required this.people,
    required this.api,
    required this.ringColor,
    this.size = 26,
    this.max = 4,
  });

  final List<ChatUser> people;
  final ChatApi? api;

  /// The colour of the gap between overlapped faces: the lane's own plate.
  final Color ringColor;
  final double size;
  final int max;

  @override
  State<WhisperFaces> createState() => _WhisperFacesState();
}

class _WhisperFacesState extends State<WhisperFaces>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.value == 0 && !_c.isAnimating) {
      if (MotionScope.of(context).calm) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final shown = widget.people.take(widget.max).toList();
    final extra = widget.people.length - shown.length;
    final s = widget.size;
    final step = s * 0.68;
    final count = shown.length + (extra > 0 ? 1 : 0);
    final width = s + step * (count - 1);

    Widget pop(int i, Widget child) => AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            // Face i starts at i * 40ms of the 420ms run.
            final t = ((_c.value * 420 - i * 40) / 260).clamp(0.0, 1.0);
            final v = Curves.easeOutBack.transform(t);
            return Transform.scale(scale: v, child: child);
          },
        );

    return SizedBox(
      width: width,
      height: s,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: step * i,
              child: pop(
                i,
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: widget.ringColor, width: 1.5),
                  ),
                  child: UserAvatar(
                    user: shown[i],
                    size: s - 3,
                    api: widget.api,
                    showStatus: false,
                  ),
                ),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: step * shown.length,
              child: pop(
                shown.length,
                Container(
                  width: s,
                  height: s,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.surfaceSunken,
                    border: Border.all(color: widget.ringColor, width: 1.5),
                  ),
                  child: Text(
                    '+$extra',
                    style: theme.bodySoft.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: theme.inkSoft,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
