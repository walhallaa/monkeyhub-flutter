import 'dart:convert' show utf8;
import 'dart:typed_data';

import '../media/file_meta.dart';

/// What the file viewer draws a document with. One value per body in
/// `viewer_registry.dart`; see docs/design/file-viewers.html for the table of
/// formats behind each.
enum ViewerKind {
  /// pdfrx: continuous pages, search, outline, thumbnails.
  pdf,

  /// Rendered markdown with a source editor behind an Edit toggle.
  markdown,

  /// Highlighted source (code, config, markup) in the text editor.
  code,

  /// Plain text in the text editor, encoding detected.
  text,

  /// Delimited rows (CSV, TSV) in the grid, cells editable.
  sheet,

  /// A JSON tree with the source one toggle away.
  json,

  /// A zip/tar/gzip listing; an entry opens in this same viewer.
  archive,

  /// A picture: the app's photo viewer, not this one.
  image,

  /// Not drawn in-app. On Apple the OS previewer (QuickLook) shows it;
  /// elsewhere the viewer shows a "can't preview" panel with Share.
  ///
  /// Office and iWork formats live here until their own bodies exist: on
  /// Apple QuickLook already renders them better than anything we could
  /// carry.
  external,
}

/// Extension sets, lowercased, no dot.
const _markdown = {'md', 'markdown', 'mdown', 'mkd', 'mdx'};
const _sheet = {'csv', 'tsv', 'tab'};
const _json = {'json', 'geojson', 'jsonc', 'json5', 'webmanifest', 'har'};
const _archive = {'zip', 'tar', 'tgz', 'gz', 'gzip', 'bz2', 'tbz', 'tbz2',
  'xz', 'txz', 'jar', 'apk', 'ipa', 'aar', 'whl', 'nupkg', 'xpi', 'crx'};
const _image = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};
const _text = {'txt', 'log', 'text', 'nfo', 'out', 'err', 'diff', 'patch',
  'srt', 'vtt', 'sub', 'license', 'readme'};

/// Source and config formats, by extension, to the highlight.js language id
/// `re_highlight` knows them by. Null-valued entries are shown as code
/// (monospace, line numbers) without highlighting.
const Map<String, String?> codeLanguageByExtension = {
  'dart': 'dart', 'js': 'javascript', 'mjs': 'javascript', 'cjs': 'javascript',
  'jsx': 'javascript', 'ts': 'typescript', 'tsx': 'typescript',
  'py': 'python', 'pyw': 'python', 'rb': 'ruby', 'go': 'go', 'rs': 'rust',
  'java': 'java', 'kt': 'kotlin', 'kts': 'kotlin', 'swift': 'swift',
  'm': 'objectivec', 'mm': 'objectivec', 'h': 'cpp', 'hpp': 'cpp',
  'c': 'c', 'cc': 'cpp', 'cpp': 'cpp', 'cxx': 'cpp', 'cs': 'csharp',
  'php': 'php', 'pl': 'perl', 'lua': 'lua', 'r': 'r', 'scala': 'scala',
  'sh': 'bash', 'bash': 'bash', 'zsh': 'bash', 'fish': 'bash',
  'ps1': 'powershell', 'bat': 'dos', 'cmd': 'dos',
  'sql': 'sql', 'graphql': 'graphql', 'gql': 'graphql',
  'html': 'xml', 'htm': 'xml', 'xhtml': 'xml', 'xml': 'xml', 'svg': 'xml',
  'plist': 'xml', 'xsd': 'xml', 'xsl': 'xml', 'gpx': 'xml', 'kml': 'xml',
  'css': 'css', 'scss': 'scss', 'sass': 'scss', 'less': 'less',
  'yaml': 'yaml', 'yml': 'yaml', 'toml': 'ini', 'ini': 'ini', 'cfg': 'ini',
  'conf': 'ini', 'properties': 'properties', 'env': 'bash',
  'gradle': 'gradle', 'groovy': 'groovy', 'cmake': 'cmake',
  'dockerfile': 'dockerfile', 'makefile': 'makefile', 'mk': 'makefile',
  'tex': 'latex', 'bib': 'latex', 'proto': 'protobuf', 'ex': 'elixir',
  'exs': 'elixir', 'erl': 'erlang', 'hs': 'haskell', 'clj': 'clojure',
  'vue': 'xml', 'svelte': 'xml', 'zig': null, 'nim': 'nim', 'ics': null,
  'vcf': null, 'vcard': null, 'csproj': 'xml', 'sln': null, 'lock': null,
  'gitignore': 'bash', 'editorconfig': 'ini',
};

/// Names that ARE the type (no extension): `Dockerfile`, `Makefile`.
const Map<String, String> _codeByName = {
  'dockerfile': 'dockerfile', 'makefile': 'makefile', 'gemfile': 'ruby',
  'podfile': 'ruby', 'rakefile': 'ruby', 'cmakelists.txt': 'cmake',
  '.gitignore': 'bash', '.env': 'bash', '.bashrc': 'bash', '.zshrc': 'bash',
};

/// Classifies a document from its name and declared type, before a byte has
/// been fetched. [sniff] refines it once bytes exist.
ViewerKind viewerKindFor({required String fileName, String? mimeType}) {
  final lower = fileName.toLowerCase().trim();
  final ext = fileExtensionOf(lower);
  if (_codeByName.containsKey(lower)) return ViewerKind.code;
  if (ext == 'pdf' || mimeType == 'application/pdf') return ViewerKind.pdf;
  if (_markdown.contains(ext) || mimeType == 'text/markdown') {
    return ViewerKind.markdown;
  }
  if (_sheet.contains(ext) ||
      mimeType == 'text/csv' ||
      mimeType == 'text/tab-separated-values') {
    return ViewerKind.sheet;
  }
  if (_json.contains(ext) || mimeType == 'application/json') {
    return ViewerKind.json;
  }
  if (_image.contains(ext)) return ViewerKind.image;
  if (_archive.contains(ext) ||
      lower.endsWith('.tar.gz') ||
      mimeType == 'application/zip' ||
      mimeType == 'application/gzip' ||
      mimeType == 'application/x-tar') {
    return ViewerKind.archive;
  }
  if (codeLanguageByExtension.containsKey(ext)) return ViewerKind.code;
  if (_text.contains(ext)) return ViewerKind.text;
  if (ext.isEmpty) {
    switch (mimeType) {
      case 'text/plain':
        return ViewerKind.text;
      case 'image/png':
      case 'image/jpeg':
      case 'image/gif':
      case 'image/webp':
      case 'image/bmp':
        return ViewerKind.image;
    }
    if (mimeType != null && mimeType.startsWith('text/')) {
      return ViewerKind.text;
    }
  }
  return ViewerKind.external;
}

/// The highlight language for a [ViewerKind.code] file, or null to show it
/// as plain monospace.
String? codeLanguageFor(String fileName) {
  final lower = fileName.toLowerCase().trim();
  return _codeByName[lower] ?? codeLanguageByExtension[fileExtensionOf(lower)];
}

/// Refines [kind] once the bytes are in.
///
/// Three corrections, all about names that say too little: a `%PDF` header
/// wins over whatever the name said; an EXTENSIONLESS zip opens as an
/// archive (a `.docx`, `.pages` or `.epub` is a zip too, and must stay with
/// its own viewer or the no-preview panel rather than list its XML parts);
/// and a file the name could not place that turns out to be text opens as
/// text, the way a `LICENSE` or an odd `.conf` should.
ViewerKind sniff(ViewerKind kind, Uint8List bytes, {required String fileName}) {
  if (bytes.length >= 4) {
    final b = bytes;
    if (b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46) {
      return ViewerKind.pdf;
    }
    final zip = b[0] == 0x50 && b[1] == 0x4B && b[2] == 0x03 && b[3] == 0x04;
    if (zip &&
        kind == ViewerKind.external &&
        fileExtensionOf(fileName.toLowerCase()).isEmpty) {
      return ViewerKind.archive;
    }
  }
  if (kind == ViewerKind.external && looksLikeText(bytes)) {
    return ViewerKind.text;
  }
  return kind;
}

/// Whether [bytes] read as text: a UTF-16 BOM, or a head with no NUL bytes
/// that decodes as UTF-8 (a cut multi-byte character at the very end is
/// allowed) or is mostly printable single-byte text.
bool looksLikeText(Uint8List bytes) {
  if (bytes.isEmpty) return true;
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xFF && bytes[1] == 0xFE) ||
          (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
    return true;
  }
  final head = bytes.length > 8192 ? Uint8List.sublistView(bytes, 0, 8192) : bytes;
  var control = 0;
  for (final c in head) {
    if (c == 0) return false;
    if (c < 0x09 || (c > 0x0D && c < 0x20)) control++;
  }
  if (control > head.length ~/ 100) return false;
  // Lenient decode, then count the damage: the 8 KB cut can split one
  // multi-byte character at the end (at most one replacement), and a text
  // that already contains a literal U+FFFD is still text.
  final decoded = utf8.decode(head, allowMalformed: true);
  var bad = 0;
  for (final r in decoded.runes) {
    if (r == 0xFFFD) bad++;
  }
  if (bad <= 2 || bad < decoded.length ~/ 200) return true;
  // Not UTF-8, but no NULs and few controls: a single-byte encoding
  // (Windows-1252, Latin-1) as long as most of it is ASCII.
  var high = 0;
  for (final c in head) {
    if (c >= 0x80) high++;
  }
  return high * 3 <= head.length;
}
