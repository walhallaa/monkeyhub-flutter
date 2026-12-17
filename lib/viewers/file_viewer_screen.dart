import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart'
    show MaterialPageRoute, Scaffold, Colors;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/generated/app_localizations.dart';
import '../media/document_preview.dart';
import '../media/document_saver.dart';
import '../media/file_meta.dart';
import '../media/file_url_cache.dart' show FileUnavailable;
import '../screens/fullscreen_image_viewer.dart';
import '../theme/layout.dart';
import '../theme/motion.dart' show MotionScope;
import '../theme/theme_scope.dart';
import '../ui/foundation/caps.dart';
import '../widgets/app_spinner.dart';
import '../widgets/app_toast.dart';
import '../widgets/ios_kit.dart';
import '../widgets/pull_down_menu.dart';
import '../widgets/pull_down_button.dart';
import '../widgets/sheet_kit.dart';
import 'file_send_scope.dart';
import 'file_type_tile.dart';
import 'viewer_controller.dart';
import 'viewer_find_bar.dart';
import 'viewer_kind.dart';
import 'viewer_registry.dart';
import 'viewer_source.dart';

/// THE file viewer: one screen for every document a chat can carry.
///
/// It owns the chrome and nothing format-specific. The body for each
/// [ViewerKind] (see `viewer_registry.dart`) owns its content and reports what
/// it supports through a [ViewerController]: find, edit, a status line, its
/// own menu entries. The rules it keeps, from docs/design/file-viewers.html:
///
///  * Opens read-only. Edit is a button (and ⌘E), never the default, so the
///    keyboard does not jump up over a document someone only wanted to read.
///  * Never changes the original. Edits leave as a copy: sent back into the
///    chat ([sendCopy]) or saved through the share sheet. Closing with edits
///    asks which, or discards.
///  * Every file opens. A format with no body gets an honest panel with Share
///    (and Quick Look on Apple), never a blank page or a silent download.
class FileViewerScreen extends StatefulWidget {
  const FileViewerScreen({
    super.key,
    required this.source,
    required this.kind,
    this.sendCopy,
  });

  final ViewerSource source;

  /// The classification by name; refined by content once loaded ([sniff]).
  final ViewerKind kind;

  /// Puts an edited copy in the chat the file came from. Null hides "Send".
  final FileSender? sendCopy;

  /// Opens [source] the best way there is.
  ///
  /// A picture with a storage id goes to the photo viewer (pinch, save,
  /// share). On Apple, a format no body renders goes straight to QuickLook,
  /// which shows Office and iWork documents better than anything this app
  /// could carry; if QuickLook declines, the viewer's no-preview panel opens
  /// instead. Everything else pushes this screen.
  static Future<void> open(
    BuildContext context,
    ViewerSource source, {
    FileSender? sendCopy,
  }) async {
    final kind =
        viewerKindFor(fileName: source.fileName, mimeType: source.mimeType);
    final storageId = source.storageId;
    final api = source.api;
    if (kind == ViewerKind.image && storageId != null && api != null) {
      return FullscreenImageViewer.open(
        context,
        storageId: storageId,
        api: api,
        message: source.message,
      );
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    if (kind == ViewerKind.external &&
        storageId != null &&
        api != null &&
        DocumentPreview.kindFor(
                mimeType: source.mimeType, fileName: source.fileName) ==
            DocumentPreviewKind.native) {
      final shown = await DocumentPreview.openNative(
          api: api, storageId: storageId, fileName: source.fileName);
      if (shown) return;
    }
    await navigator.push(MaterialPageRoute<void>(
      builder: (_) =>
          FileViewerScreen(source: source, kind: kind, sendCopy: sendCopy),
    ));
  }

  @override
  State<FileViewerScreen> createState() => _FileViewerScreenState();
}

enum _Menu { share, saveCopy, sendCopy, quickLook, revert, body }

class _FileViewerScreenState extends State<FileViewerScreen> {
  late Future<Uint8List> _load = widget.source.load();
  late ViewerController _controller = _newController();

  /// Bumped by Revert: rebuilds the body from the original bytes with a
  /// fresh controller.
  int _generation = 0;
  bool _finding = false;
  bool _working = false;

  ViewerController _newController() =>
      ViewerController(openNested: _openNested)..addListener(_changed);

  void _changed() {
    if (!mounted) return;
    // A body that drops find support (or never had it) closes the bar.
    if (_finding && _controller.find == null) _finding = false;
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _controller.dispose();
    super.dispose();
  }

  void _openNested(ViewerSource source) =>
      FileViewerScreen.open(context, source, sendCopy: widget.sendCopy);

  String get _name => widget.source.fileName;

  String _editedName(AppLocalizations l10n) {
    final ext = fileExtensionOf(_name);
    final base = ext.isEmpty ? _name : _name.substring(0, _name.length - ext.length - 1);
    final named = l10n.fileViewerEditedName(base.isEmpty ? 'document' : base);
    return ext.isEmpty ? named : '$named.$ext';
  }

  String get _mime => widget.source.mimeType ?? mimeTypeForFileName(_name);

  Rect? _originRect() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final size = box.size;
    // The top-right corner, where the More button sits: what an iPad's
    // share popover should point at.
    return box.localToGlobal(Offset(size.width - 60, 0)) & const Size(44, 44);
  }

  // ---- actions --------------------------------------------------------------

  Future<void> _shareOriginal() async {
    final l10n = AppLocalizations.of(context);
    final toast = AppToast.of(context);
    final origin = _originRect();
    try {
      final bytes = await _load;
      await DocumentSaver.shareBytes(bytes,
          fileName: _name, mimeType: _mime, originRect: origin);
    } catch (_) {
      toast.show(l10n.fileMessageOpenFailed, tone: ToastTone.danger);
    }
  }

  Future<Uint8List?> _exportEdits() async {
    final export = _controller.exportEdited;
    if (export == null) return null;
    setState(() => _working = true);
    try {
      return await export();
    } catch (_) {
      if (mounted) {
        AppToast.of(context).show(AppLocalizations.of(context).fileMessageOpenFailed,
            tone: ToastTone.danger);
      }
      return null;
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  /// Returns whether the copy left (so a closing guard may go on closing).
  Future<bool> _sendCopy() async {
    final send = widget.sendCopy;
    if (send == null) return false;
    final l10n = AppLocalizations.of(context);
    final toast = AppToast.of(context);
    final bytes = await _exportEdits();
    if (bytes == null || !mounted) return false;
    if (bytes.length > kMaxFileUploadBytes) {
      toast.show(l10n.fileViewerCopyTooBig(formatFileSize(kMaxFileUploadBytes)),
          tone: ToastTone.danger);
      return false;
    }
    send(bytes, _editedName(l10n), replyTo: widget.source.message);
    HapticFeedback.lightImpact();
    toast.show(l10n.fileViewerSent);
    _controller.markDirty(false);
    _controller.editing = false;
    return true;
  }

  Future<bool> _saveCopy() async {
    final l10n = AppLocalizations.of(context);
    final origin = _originRect();
    final bytes = await _exportEdits();
    if (bytes == null || !mounted) return false;
    try {
      await DocumentSaver.shareBytes(bytes,
          fileName: _editedName(l10n), mimeType: _mime, originRect: origin);
      return true;
    } catch (_) {
      if (mounted) {
        AppToast.of(context).show(l10n.fileMessageOpenFailed, tone: ToastTone.danger);
      }
      return false;
    }
  }

  Future<void> _quickLook() async {
    final l10n = AppLocalizations.of(context);
    final toast = AppToast.of(context);
    try {
      final bytes = await _load;
      final shown = await DocumentPreview.showBytes(bytes, fileName: _name);
      if (!shown) toast.show(l10n.fileMessageOpenFailed, tone: ToastTone.danger);
    } catch (_) {
      toast.show(l10n.fileMessageOpenFailed, tone: ToastTone.danger);
    }
  }

  void _revert() {
    _controller.removeListener(_changed);
    _controller.dispose();
    setState(() {
      _controller = _newController();
      _generation++;
      _finding = false;
    });
  }

  void _toggleEdit() {
    if (!_controller.editable) return;
    HapticFeedback.selectionClick();
    _controller.editing = !_controller.editing;
  }

  void _openFind() {
    if (_controller.find == null) return;
    setState(() => _finding = true);
  }

  void _closeFind() {
    _controller.find?.clear();
    setState(() => _finding = false);
  }

  /// The close guard: send, save, discard, or stay.
  Future<void> _confirmClose() async {
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final choice = await showIosActionSheet<_Menu>(
      context,
      title: l10n.fileViewerCloseTitle,
      message: l10n.fileViewerCloseMessage,
      icon: CupertinoIcons.doc_text,
      cancelLabel: l10n.fileViewerKeepEditing,
      actions: [
        if (widget.sendCopy != null)
          IosSheetAction(
              label: l10n.fileViewerSendCopy, value: _Menu.sendCopy, prominent: true),
        IosSheetAction(label: l10n.fileViewerSaveCopy, value: _Menu.saveCopy),
        IosSheetAction(
            label: l10n.fileViewerDiscard, value: _Menu.revert, destructive: true),
      ],
    );
    if (!mounted || choice == null) return;
    final bool leave;
    switch (choice) {
      case _Menu.sendCopy:
        leave = await _sendCopy();
      case _Menu.saveCopy:
        leave = await _saveCopy();
        if (leave) _controller.markDirty(false);
      case _Menu.revert:
        leave = true;
        _controller.markDirty(false);
      default:
        leave = false;
    }
    if (leave && mounted) navigator.pop();
  }

  // ---- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final mod = Caps.appleLook ? (meta: true, control: false) : (meta: false, control: true);
    SingleActivator key(LogicalKeyboardKey k, {bool shift = false}) =>
        SingleActivator(k, meta: mod.meta, control: mod.control, shift: shift);

    return PopScope(
      canPop: !_controller.dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmClose();
      },
      child: CallbackShortcuts(
        bindings: {
          key(LogicalKeyboardKey.keyF): _openFind,
          key(LogicalKeyboardKey.keyE): _toggleEdit,
          key(LogicalKeyboardKey.keyS): () {
            if (_controller.dirty) _saveCopy();
          },
          key(LogicalKeyboardKey.keyG): () => _controller.find?.next(),
          key(LogicalKeyboardKey.keyG, shift: true): () =>
              _controller.find?.previous(),
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_finding) {
              _closeFind();
            } else {
              Navigator.of(context).maybePop();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              children: [
                theme.backgroundLayer(context),
                SafeArea(
                  bottom: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                        child: _bar(context),
                      ),
                      AnimatedSize(
                        duration: MotionScope.of(context)
                            .d(const Duration(milliseconds: 200)),
                        curve: Curves.easeOutCubic,
                        child: _finding && _controller.find != null
                            ? Padding(
                                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                                child: ViewerFindBar(
                                  find: _controller.find!,
                                  onClose: _closeFind,
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      const SizedBox(height: 6),
                      Expanded(child: _content(context)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context) {
    final theme = ThemeScope.of(context);
    final l10n = AppLocalizations.of(context);
    final c = _controller;
    final status = c.status;
    final subtitle = [
      ?status,
      if (status == null && widget.source.size != null)
        formatFileSize(widget.source.size!),
    ].join();

    final menu = <PullDownItem<Object>>[
      if (c.dirty && widget.sendCopy != null)
        PullDownItem(
            value: _Menu.sendCopy,
            label: l10n.fileViewerSendCopy,
            icon: CupertinoIcons.paperplane),
      if (c.dirty)
        PullDownItem(
            value: _Menu.saveCopy,
            label: l10n.fileViewerSaveCopy,
            icon: CupertinoIcons.square_arrow_down),
      for (final (i, a) in c.actions.indexed)
        PullDownItem(
            value: i,
            label: a.label,
            icon: a.icon,
            startsGroup: i == 0 && c.dirty),
      PullDownItem(
          value: _Menu.share,
          label: l10n.fileViewerShare,
          icon: CupertinoIcons.share,
          startsGroup: c.actions.isNotEmpty || c.dirty),
      if (DocumentPreview.nativeAvailable)
        PullDownItem(
            value: _Menu.quickLook,
            label: l10n.fileViewerOpenNative,
            icon: CupertinoIcons.eye),
      if (c.dirty)
        PullDownItem(
            value: _Menu.revert,
            label: l10n.fileViewerRevert,
            icon: CupertinoIcons.arrow_counterclockwise,
            destructive: true,
            startsGroup: true),
    ];

    return PageBar(
      edge: 0,
      titleInset: c.editable ? 132 : 96,
      leading: const GlassBackButton(),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.bodyEmph.copyWith(color: theme.ink),
          ),
          if (subtitle.isNotEmpty || c.dirty)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (c.dirty) ...[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                        color: theme.accent, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text(l10n.fileViewerEditedTag,
                      style: theme.caption.copyWith(color: theme.accent)),
                  if (subtitle.isNotEmpty)
                    Text('  ·  ', style: theme.caption.copyWith(color: theme.inkMuted)),
                ],
                Flexible(
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.caption.copyWith(
                      color: theme.inkMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
      actions: [
        if (c.find != null && !_finding)
          GlassIconButton(
            icon: CupertinoIcons.search,
            semanticLabel: l10n.fileViewerFind,
            onTap: _openFind,
          ),
        if (c.editable)
          GlassPillButton(
            label: c.editing ? l10n.fileViewerDone : l10n.fileViewerEdit,
            onTap: _toggleEdit,
          ),
        if (_working)
          const SizedBox(width: 44, height: 44, child: Center(child: AppSpinner()))
        else
          PullDownButton<Object>(
            icon: CupertinoIcons.ellipsis,
            semanticLabel: l10n.fileViewerMore,
            items: menu,
            onSelected: (v) {
              if (v is int) {
                if (v < c.actions.length) c.actions[v].onSelected();
                return;
              }
              switch (v as _Menu) {
                case _Menu.share:
                  _shareOriginal();
                case _Menu.saveCopy:
                  _saveCopy();
                case _Menu.sendCopy:
                  _sendCopy();
                case _Menu.quickLook:
                  _quickLook();
                case _Menu.revert:
                  _revert();
                case _Menu.body:
                  break;
              }
            },
          ),
      ],
    );
  }

  Widget _content(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _load,
      builder: (context, snap) {
        final Widget child;
        if (snap.connectionState != ConnectionState.done) {
          child = _Loading(source: widget.source);
        } else if (snap.hasError) {
          child = _Failed(
            unavailable: snap.error is FileUnavailable,
            onRetry: () => setState(() => _load = widget.source.load()),
          );
        } else {
          final bytes = snap.data!;
          final kind = sniff(widget.kind, bytes, fileName: _name);
          switch (kind) {
            case ViewerKind.external:
              child = _NoPreview(
                fileName: _name,
                onShare: _shareOriginal,
                onQuickLook: DocumentPreview.nativeAvailable ? _quickLook : null,
              );
            case ViewerKind.image:
              child = _MemoryImage(bytes: bytes);
            default:
              child = KeyedSubtree(
                key: ValueKey(_generation),
                child: buildViewerBody(ViewerBodyContext(
                  bytes: bytes,
                  source: widget.source,
                  kind: kind,
                  controller: _controller,
                )),
              );
          }
        }
        return AnimatedSwitcher(
          duration: MotionScope.of(context).d(const Duration(milliseconds: 180)),
          child: child,
        );
      },
    );
  }
}

/// While the bytes come in: the file's tile, name and size, and a spinner,
/// so the screen says WHAT is loading rather than only that something is.
class _Loading extends StatelessWidget {
  const _Loading({required this.source});
  final ViewerSource source;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FileTypeTile(fileName: source.fileName, size: 64),
          const SizedBox(height: 18),
          const AppSpinner(),
          if (source.size != null) ...[
            const SizedBox(height: 10),
            Text(formatFileSize(source.size!),
                style: theme.caption.copyWith(color: theme.inkMuted)),
          ],
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.unavailable, required this.onRetry});
  final bool unavailable;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = ThemeScope.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.exclamationmark_triangle,
                size: 40, color: theme.inkMuted),
            const SizedBox(height: 14),
            Text(
              unavailable ? l10n.fileMessageUnavailable : l10n.fileMessageOpenFailed,
              style: theme.bodySoft,
              textAlign: TextAlign.center,
            ),
            // A gone blob stays gone; only a transport failure is worth a retry.
            if (!unavailable) ...[
              const SizedBox(height: 20),
              SheetActionButton(
                label: l10n.fileViewerTryAgain,
                onTap: onRetry,
                tonal: true,
                expand: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The honest end of the line: a format nothing here renders.
class _NoPreview extends StatelessWidget {
  const _NoPreview({
    required this.fileName,
    required this.onShare,
    this.onQuickLook,
  });

  final String fileName;
  final VoidCallback onShare;
  final VoidCallback? onQuickLook;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = ThemeScope.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(32, 24, 32, edgeToEdgeBottom(context, 24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FileTypeTile(fileName: fileName, size: 72),
              const SizedBox(height: 20),
              Text(l10n.fileViewerNoPreviewTitle,
                  style: theme.bodyEmph.copyWith(color: theme.ink),
                  textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                l10n.fileViewerNoPreviewMessage(fileTypeBadge(fileName)),
                style: theme.bodySoft,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SheetActionButton(
                label: l10n.fileViewerShare,
                icon: CupertinoIcons.share,
                onTap: onShare,
              ),
              if (onQuickLook != null) ...[
                const SizedBox(height: 10),
                SheetActionButton(
                  label: l10n.fileViewerOpenNative,
                  icon: CupertinoIcons.eye,
                  tonal: true,
                  onTap: onQuickLook,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A picture that came out of an archive (no storage id, so not the photo
/// viewer): pinch and pan, nothing else.
class _MemoryImage extends StatelessWidget {
  const _MemoryImage({required this.bytes});
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return InteractiveViewer(
      maxScale: 6,
      child: Center(
        child: Image.memory(
          bytes,
          fit: BoxFit.contain,
          errorBuilder: (context, _, _) => Icon(CupertinoIcons.photo,
              size: 40, color: ThemeScope.of(context).inkMuted),
        ),
      ),
    );
  }
}
