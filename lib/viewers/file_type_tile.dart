import 'package:flutter/widgets.dart';

import '../media/file_meta.dart';
import '../theme/theme_preference.dart' show AppThemeBrightness;
import '../theme/theme_scope.dart';

/// Families a document's type badge is tinted by, so a PDF reads as a PDF at
/// a glance before its name is read: Telegram's and iOS Files' habit.
enum FileFamily { pdf, doc, sheet, slides, book, archive, code, text, media, other }

const _family = <String, FileFamily>{
  'pdf': FileFamily.pdf,
  'doc': FileFamily.doc, 'docx': FileFamily.doc, 'odt': FileFamily.doc,
  'rtf': FileFamily.doc, 'pages': FileFamily.doc,
  'xls': FileFamily.sheet, 'xlsx': FileFamily.sheet, 'ods': FileFamily.sheet,
  'csv': FileFamily.sheet, 'tsv': FileFamily.sheet, 'numbers': FileFamily.sheet,
  'ppt': FileFamily.slides, 'pptx': FileFamily.slides, 'odp': FileFamily.slides,
  'key': FileFamily.slides,
  'epub': FileFamily.book, 'mobi': FileFamily.book, 'azw3': FileFamily.book,
  'fb2': FileFamily.book, 'cbz': FileFamily.book,
  'zip': FileFamily.archive, 'tar': FileFamily.archive, 'gz': FileFamily.archive,
  'tgz': FileFamily.archive, 'rar': FileFamily.archive, '7z': FileFamily.archive,
  'bz2': FileFamily.archive, 'xz': FileFamily.archive,
  'txt': FileFamily.text, 'md': FileFamily.text, 'log': FileFamily.text,
  'markdown': FileFamily.text,
  'mp3': FileFamily.media, 'm4a': FileFamily.media, 'wav': FileFamily.media,
  'mp4': FileFamily.media, 'mov': FileFamily.media, 'png': FileFamily.media,
  'jpg': FileFamily.media, 'jpeg': FileFamily.media, 'gif': FileFamily.media,
  'heic': FileFamily.media, 'webp': FileFamily.media, 'svg': FileFamily.media,
};

const _code = {
  'dart', 'js', 'ts', 'tsx', 'jsx', 'py', 'rb', 'go', 'rs', 'java', 'kt',
  'swift', 'c', 'h', 'cpp', 'cs', 'php', 'sh', 'sql', 'html', 'css', 'json',
  'yaml', 'yml', 'xml', 'toml', 'ini',
};

FileFamily fileFamilyOf(String fileName) {
  final ext = fileExtensionOf(fileName);
  if (_code.contains(ext)) return FileFamily.code;
  return _family[ext] ?? FileFamily.other;
}

/// The family tints. Content identity colours, like a brand mark, so they are
/// fixed hues rather than theme tokens; each has a light-theme and a
/// dark-theme value tuned for contrast on that theme's plates. [FileFamily.other]
/// uses the theme's own ink so an unknown file stays quiet.
Color? _tint(FileFamily f, {required bool light}) {
  switch (f) {
    case FileFamily.pdf:
      return light ? const Color(0xFFD93A2B) : const Color(0xFFFF6B5E);
    case FileFamily.doc:
      return light ? const Color(0xFF2B6CD9) : const Color(0xFF6FA3FF);
    case FileFamily.sheet:
      return light ? const Color(0xFF1E8E4F) : const Color(0xFF4FD18A);
    case FileFamily.slides:
      return light ? const Color(0xFFD9761E) : const Color(0xFFFFA65C);
    case FileFamily.book:
      return light ? const Color(0xFF8A5CD9) : const Color(0xFFB794FF);
    case FileFamily.archive:
      return light ? const Color(0xFF8C6A3F) : const Color(0xFFD1AE7E);
    case FileFamily.code:
      return light ? const Color(0xFF3F7F8C) : const Color(0xFF6CC7D6);
    case FileFamily.text:
    case FileFamily.media:
    case FileFamily.other:
      return null;
  }
}

/// A document's type badge: a rounded tile with its extension (`PDF`,
/// `DOCX`, `FILE`), tinted by [FileFamily]. Used by the viewer's loading and
/// no-preview states and the archive listing; [size] scales the whole tile.
class FileTypeTile extends StatelessWidget {
  const FileTypeTile({
    super.key,
    required this.fileName,
    this.size = 40,
    this.ink,
  });

  final String fileName;
  final double size;

  /// Overrides the tint, as the chat bubble does with its own ink.
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final theme = ThemeScope.of(context);
    final color = ink ??
        _tint(fileFamilyOf(fileName), light: theme.isLight) ??
        theme.inkSoft;
    final scale = size / 40;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(theme.radiusSm * scale),
        border: Border.all(
            color: color.withValues(alpha: 0.22), width: 0.8 * scale),
      ),
      child: Text(
        fileTypeBadge(fileName),
        maxLines: 1,
        style: theme.monoTiny.copyWith(
          color: color,
          letterSpacing: 0.2 * scale,
          fontSize: 9.5 * scale,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
