import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../backend/chat_api.dart';
import '../data/settings_store.dart';
import '../l10n/generated/app_localizations.dart';
import '../models/chat_user.dart';
import '../models/whisper.dart';
import '../theme/motion.dart';
import '../theme/theme_scope.dart';
import '../theme/whisper_palette.dart';
import 'adaptive_sheet.dart';
import 'chrome_motion.dart';
import 'ios_kit.dart';
import 'search_field.dart';
import 'sheet_kit.dart';
import 'user_avatar.dart';
import 'whisper_glyph.dart';
import 'whisper_text.dart';

/// What the picker resolved to. [ids] is the audience; [everyone] means "all
/// of them": the caller ends whisper mode and sends normally.
class WhisperPickResult {
  const WhisperPickResult.list(List<String> this.ids) : everyone = false;
  const WhisperPickResult.everyone()
      : ids = null,
        everyone = true;

  final List<String>? ids;
  final bool everyone;
}

/// "Whisper to": the sheet that chooses who a whisper goes to
/// (docs/design/whispers.html 4.2). It does ONE thing, choose people, and
/// sends nothing: the result opens whisper mode in the composer.
///
/// [members] names everyone the room's roster holds; the sheet asks the server
/// once for who is pickable (`whispers:candidates`, a one-shot query, never a
/// subscription) and draws only people it can name. [initial] is the current
/// audience when reopened from the lane.
Future<WhisperPickResult?> showWhisperPickerSheet(
  BuildContext context, {
  required ChatApi api,
  required String roomId,
  required Map<String, ChatUser> members,
  List<String> initial = const [],
}) {
  return showAdaptiveSheet<WhisperPickResult>(
    context,
    useSafeArea: true,
    builder: (_) => WhisperPickerSheet(
      api: api,
      roomId: roomId,
      members: members,
      initial: initial,
    ),
  );
}

class WhisperPickerSheet extends StatefulWidget {
  const WhisperPickerSheet({
    super.key,
    required this.api,
    required this.roomId,
    required this.members,
    this.initial = const [],
    this.candidatesLoader,
  });

  final ChatApi api;
  final String roomId;
  final Map<String, ChatUser> members;
  final List<String> initial;

  /// A test seam: replaces the server read.
  final Future<WhisperCandidates> Function()? candidatesLoader;

  @override
  State<WhisperPickerSheet> createState() => _WhisperPickerSheetState();
}

class _WhisperPickerSheetState extends State<WhisperPickerSheet> {
  final _search = TextEditingController();
  WhisperCandidates? _cands;
  bool _failed = false;

  /// The ticked people, as ids.
  final Set<String> _picked = {};

  /// "Everyone but…" was used: unticked rows read "won't see it" from then on.
  bool _everyoneBut = false;
  final List<Timer> _timers = [];

  @override
  void initState() {
    super.initState();
    _picked.addAll(widget.initial);
    _load();
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final c = await (widget.candidatesLoader?.call() ??
          widget.api.whisperCandidates(roomId: widget.roomId));
      if (!mounted) return;
      setState(() {
        _cands = c;
        // Whoever was ticked and can no longer be whispered to drops out.
        _picked.retainAll(_pickableIds(c));
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  /// People the roster can name, in name order: the rows.
  List<({ChatUser user, bool ready})> _people(WhisperCandidates c) {
    final out = <({ChatUser user, bool ready})>[];
    for (final p in c.people) {
      final u = widget.members[p.userId];
      if (u != null) out.add((user: u, ready: p.ready));
    }
    out.sort((a, b) => a.user.displayName
        .toLowerCase()
        .compareTo(b.user.displayName.toLowerCase()));
    return out;
  }

  Set<String> _pickableIds(WhisperCandidates c) => {
        for (final p in _people(c))
          if (p.ready) p.user.id,
      };

  void _toggle(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_picked.remove(id)) _picked.add(id);
    });
  }

  /// "Everyone but…": ticks everyone top to bottom, 18ms apart (capped at
  /// 300ms in all), with one light impact. Tapping it again clears everyone.
  void _everyoneButTap(List<String> pickable) {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    final all = pickable.isNotEmpty && _picked.length == pickable.length;
    if (all) {
      HapticFeedback.selectionClick();
      setState(() {
        _picked.clear();
        _everyoneBut = false;
      });
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _everyoneBut = true);
    final calm = MotionScope.of(context).calm;
    final step = pickable.isEmpty
        ? 0
        : (300 / pickable.length).clamp(0, 18).floor();
    for (var i = 0; i < pickable.length; i++) {
      final id = pickable[i];
      if (calm || step == 0) {
        _picked.add(id);
        continue;
      }
      _timers.add(Timer(Duration(milliseconds: step * i), () {
        if (!mounted) return;
        setState(() => _picked.add(id));
      }));
    }
    if (calm || step == 0) setState(() {});
  }

  void _finish(WhisperCandidates c, {required bool everyone}) {
    if (everyone) {
      Navigator.of(context).pop(const WhisperPickResult.everyone());
      return;
    }
    final order = [for (final p in _people(c)) p.user.id];
    final ids = [
      for (final id in order)
        if (_picked.contains(id)) id,
    ];
    if (ids.isEmpty) return;
    SettingsStore.instance.rememberWhisperList(widget.roomId, ids);
    Navigator.of(context).pop(WhisperPickResult.list(ids));
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final c = _cands;

    if (c == null) {
      return SheetFrame(
        title: l10n.whisperPickerTitle,
        onClose: () => Navigator.of(context).pop(),
        child: _failed
            ? EmptyLine(
                l10n.whisperPickerError,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 30),
              )
            : const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(child: CupertinoActivityIndicator()),
              ),
      );
    }

    final people = _people(c);
    final pickable = [
      for (final p in people)
        if (p.ready) p.user.id,
    ];
    final q = _search.text.trim().toLowerCase();
    final visible = q.isEmpty
        ? people
        : people
            .where((p) =>
                p.user.displayName.toLowerCase().contains(q) ||
                p.user.username.toLowerCase().contains(q))
            .toList();
    final showEveryoneBut = pickable.length >= 3 && pickable.length <= 33;
    // "Everyone" means every person in the room, not every pickable one: with
    // Göksu on an old build, ticking the only other ready person is still a
    // whisper (Göksu must not see it), never a normal send.
    final allPicked = people.isNotEmpty &&
        pickable.length == people.length &&
        _picked.length == pickable.length;
    final over = _picked.length > c.max;

    final recents = [
      for (final ids in SettingsStore.instance.whisperRecent(widget.roomId))
        if (ids.every(pickable.contains)) ids,
    ];

    // Summary: both sides, by name.
    String summary;
    if (_picked.isEmpty) {
      summary = l10n.whisperSummaryNone;
    } else if (allPicked) {
      summary = l10n.whisperSummaryEveryone;
    } else {
      final sees = [
        for (final p in people)
          if (_picked.contains(p.user.id)) p.user.displayName,
      ];
      final wont = [
        for (final p in people)
          if (!_picked.contains(p.user.id)) p.user.displayName,
      ];
      summary = l10n.whisperSummarySee(sees.length, whisperNames(l10n, sees));
      if (wont.isNotEmpty) {
        summary +=
            ' ${l10n.whisperSummaryWont(wont.length, whisperNames(l10n, wont))}';
      }
    }

    final canConfirm = _picked.isNotEmpty && !over;

    return SheetFrame(
      title: l10n.whisperPickerTitle,
      onClose: () => Navigator.of(context).pop(),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The summary names who will see it AND who won't, so the line is
          // the last thing read before Send; it slides when it changes.
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: SlideSwap(
              alignment: Alignment.center,
              child: Text(
                summary,
                key: ValueKey(summary),
                textAlign: TextAlign.center,
                style: theme.bodySoft.copyWith(
                  fontSize: 14,
                  height: 1.3,
                  color: theme.inkSoft,
                ),
              ),
            ),
          ),
          SheetActionButton(
            label: allPicked
                ? l10n.whisperSendEveryone
                : l10n.whisperButton(_picked.length),
            onTap: canConfirm ? () => _finish(c, everyone: allPicked) : null,
          ),
        ],
      ),
      child: people.isEmpty
          ? EmptyLine(
              l10n.whisperPickerEmpty,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 30),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (people.length > 8) ...[
                    SearchField(
                      controller: _search,
                      hintText: l10n.whisperSearchHint,
                      onChanged: (_) => setState(() {}),
                      showCancel: false,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (recents.isNotEmpty && q.isEmpty) ...[
                    GroupedHeader(l10n.whisperRecent),
                    _RecentChips(
                      lists: recents,
                      members: widget.members,
                      onPick: (ids) {
                        SettingsStore.instance
                            .rememberWhisperList(widget.roomId, ids);
                        Navigator.of(context)
                            .pop(WhisperPickResult.list(ids));
                      },
                    ),
                    const SizedBox(height: 14),
                  ],
                  SheetRise(
                    child: SheetGroup(
                      children: [
                        if (showEveryoneBut && q.isEmpty)
                          PersonRow(
                            avatar: _EveryoneGlyph(),
                            title: l10n.whisperEveryoneBut,
                            trailing:
                                SelectionCheck(picked: allPicked),
                            semanticLabel: l10n.whisperEveryoneBut,
                            onTap: () => _everyoneButTap(pickable),
                          ),
                        for (final p in visible)
                          _Row(
                            key: ValueKey(p.user.id),
                            user: p.user,
                            api: widget.api,
                            ready: p.ready,
                            picked: _picked.contains(p.user.id),
                            wontSee: _everyoneBut &&
                                p.ready &&
                                !_picked.contains(p.user.id),
                            onTap: () => _toggle(p.user.id),
                          ),
                      ],
                    ),
                  ),
                  if (c.capped)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: Text(
                        l10n.whisperPickerCapped,
                        textAlign: TextAlign.center,
                        style: groupedFooterStyle(theme),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
    );
  }
}

class _EveryoneGlyph extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return Container(
      width: kPersonRowAvatar,
      height: kPersonRowAvatar,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.whisper.softWash,
      ),
      child: WhisperGlyphIcon(color: theme.whisper.ink, size: 22),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.user,
    required this.api,
    required this.ready,
    required this.picked,
    required this.wontSee,
    required this.onTap,
  });

  final ChatUser user;
  final ChatApi api;
  final bool ready;
  final bool picked;
  final bool wontSee;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final name = user.displayName;
    final reason = !ready ? l10n.whisperNeedsUpdate : null;
    return PersonRow(
      avatar: UserAvatar(
        user: user,
        size: kPersonRowAvatar,
        api: api,
        showStatus: false,
      ),
      title: name,
      subtitle: reason,
      // A person left out reads in the warn tone, so whoever is NOT in is the
      // thing that stands out after "Everyone but…".
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (wontSee) ...[
            Text(
              l10n.whisperWontSee,
              style: groupedMetaStyle(theme).copyWith(color: theme.danger),
            ),
            const SizedBox(width: 8),
          ],
          SelectionCheck(
            picked: picked,
            enabled: ready,
            color: theme.whisper.hush,
          ),
        ],
      ),
      enabled: ready,
      semanticLabel: [
        name,
        ?reason,
        if (wontSee) l10n.whisperWontSee,
      ].join(', '),
      onTap: ready ? onTap : null,
    );
  }
}

class _RecentChips extends StatelessWidget {
  const _RecentChips({
    required this.lists,
    required this.members,
    required this.onPick,
  });

  final List<List<String>> lists;
  final Map<String, ChatUser> members;
  final ValueChanged<List<String>> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: lists.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final ids = lists[i];
          final label = [
            for (final id in ids) members[id]?.displayName ?? '',
          ].where((n) => n.isNotEmpty).join(' + ');
          return SpringPress(
            onTap: () => onPick(ids),
            semanticLabel: label,
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: theme.whisper.softWash,
                border: Border.all(color: theme.whisper.hairline, width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WhisperGlyphIcon(color: theme.whisper.ink, size: 15),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    maxLines: 1,
                    style: theme.bodySoft.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: theme.whisper.ink,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
