
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

/// Largest entry the viewer will decompress into memory.
const int kArchiveMaxEntryBytes = 50 * 1024 * 1024;

/// An entry bigger than this that expands more than [kArchiveMaxRatio] times
/// is treated as a decompression bomb and refused.
const int kArchiveBombFloor = 10 * 1024 * 1024;
const int kArchiveMaxRatio = 100;

/// Largest tar-in-gzip the viewer will inflate just to list it.
const int _kMaxTarListBytes = 256 * 1024 * 1024;

enum ArchiveFormat { zip, tar, gzip, bzip2, xz, unknown }

/// One listed entry. Plain data so it crosses the isolate boundary.
class ArchiveEntryInfo {
  const ArchiveEntryInfo({
    required this.path,
    required this.isDir,
    required this.size,
    this.compressedSize,
    this.modified,
    this.encrypted = false,
  });

  /// Normalised: forward slashes, no leading `./` or `/`, no trailing `/`.
  final String path;
  final bool isDir;

  /// Uncompressed bytes; 0 when the format does not say (bz2/xz single file).
  final int size;
  final int? compressedSize;
  final DateTime? modified;
  final bool encrypted;

  String get name => path.contains('/') ? path.substring(path.lastIndexOf('/') + 1) : path;
}

class ArchiveListing {
  const ArchiveListing({
    required this.format,
    this.entries = const [],
    this.failed = false,
  });

  final ArchiveFormat format;
  final List<ArchiveEntryInfo> entries;
  final bool failed;
}

enum ArchiveExtractError { encrypted, tooBig, bomb, failed }

class ArchiveExtractResult {
  const ArchiveExtractResult({this.bytes, this.error});
  final Uint8List? bytes;
  final ArchiveExtractError? error;
}

ArchiveFormat sniffArchiveFormat(Uint8List b, String fileName) {
  bool starts(List<int> m) {
    if (b.length < m.length) return false;
    for (var i = 0; i < m.length; i++) {
      if (b[i] != m[i]) return false;
    }
    return true;
  }

  if (starts(const [0x50, 0x4B])) return ArchiveFormat.zip;
  if (starts(const [0x1F, 0x8B])) return ArchiveFormat.gzip;
  if (starts(const [0x42, 0x5A, 0x68])) return ArchiveFormat.bzip2;
  if (starts(const [0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00])) return ArchiveFormat.xz;
  if (_looksLikeTar(b)) return ArchiveFormat.tar;
  return ArchiveFormat.unknown;
}

bool _looksLikeTar(Uint8List b) {
  if (b.length < 265) return false;
  const magic = [0x75, 0x73, 0x74, 0x61, 0x72]; // "ustar"
  for (var i = 0; i < 5; i++) {
    if (b[257 + i] != magic[i]) return false;
  }
  return true;
}

String _lowerName(String n) => n.toLowerCase();

/// Whether the compressed single stream named [fileName] wraps a tarball.
bool wrapsTar(String fileName) {
  final n = _lowerName(fileName);
  return n.endsWith('.tar.gz') ||
      n.endsWith('.tgz') ||
      n.endsWith('.tar.bz2') ||
      n.endsWith('.tbz') ||
      n.endsWith('.tbz2') ||
      n.endsWith('.tar.xz') ||
      n.endsWith('.txz');
}

/// `report.csv.gz` → `report.csv`; anything else gets a `.out` tail.
String strippedCompressionName(String fileName) {
  final n = fileName;
  final l = n.toLowerCase();
  for (final ext in const ['.gzip', '.gz', '.bz2', '.xz']) {
    if (l.endsWith(ext) && n.length > ext.length) {
      return n.substring(0, n.length - ext.length);
    }
  }
  return '$n.out';
}

/// gzip's trailer holds the uncompressed length mod 2^32: free to read, and
/// exact for anything under 4 GB, which is every file we would open.
int gzipIsize(Uint8List b) {
  if (b.length < 4) return 0;
  final o = b.length - 4;
  return b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);
}

String normalizeEntryPath(String raw) {
  var p = raw.replaceAll('\\', '/');
  while (p.startsWith('./')) {
    p = p.substring(2);
  }
  while (p.startsWith('/')) {
    p = p.substring(1);
  }
  while (p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}

bool isHiddenEntry(String path) {
  if (path.startsWith('__MACOSX/') || path == '__MACOSX') return true;
  final base = path.contains('/') ? path.substring(path.lastIndexOf('/') + 1) : path;
  return base == '.DS_Store';
}

DateTime? _tarTime(int secs) =>
    secs > 0 ? DateTime.fromMillisecondsSinceEpoch(secs * 1000, isUtc: true) : null;

Uint8List? _inflateWrapped(Uint8List bytes, ArchiveFormat f) {
  switch (f) {
    case ArchiveFormat.gzip:
      return GZipDecoder().decodeBytes(bytes);
    case ArchiveFormat.bzip2:
      return BZip2Decoder().decodeBytes(bytes);
    case ArchiveFormat.xz:
      return XZDecoder().decodeBytes(bytes);
    default:
      return null;
  }
}

/// True when inflating [bytes] fully just to list it is unsafe.
bool _listingTooRisky(Uint8List bytes, ArchiveFormat f) {
  if (f == ArchiveFormat.gzip) {
    final isize = gzipIsize(bytes);
    if (isize > _kMaxTarListBytes) return true;
    if (isize > kArchiveBombFloor && isize / bytes.length > kArchiveMaxRatio) {
      return true;
    }
  } else if (bytes.length > 40 * 1024 * 1024) {
    // bz2/xz do not state their output size; a big one could expand without
    // bound, so only modest ones are inflated for a listing.
    return true;
  }
  return false;
}

/// Lists [bytes]. Runnable in an isolate.
ArchiveListing listArchive(({Uint8List bytes, String fileName}) args) {
  final bytes = args.bytes;
  final format = sniffArchiveFormat(bytes, args.fileName);
  try {
    switch (format) {
      case ArchiveFormat.zip:
        return ArchiveListing(format: format, entries: _listZip(bytes));
      case ArchiveFormat.tar:
        return ArchiveListing(
            format: format, entries: _listTar(TarDecoder().decodeBytes(bytes)));
      case ArchiveFormat.gzip:
      case ArchiveFormat.bzip2:
      case ArchiveFormat.xz:
        if (wrapsTar(args.fileName)) {
          if (_listingTooRisky(bytes, format)) {
            return const ArchiveListing(format: ArchiveFormat.unknown, failed: true);
          }
          final tar = _inflateWrapped(bytes, format)!;
          return ArchiveListing(
              format: format,
              entries: _listTar(TarDecoder().decodeBytes(tar)));
        }
        // A single compressed file: one entry, nothing inflated yet.
        return ArchiveListing(format: format, entries: [
          ArchiveEntryInfo(
            path: strippedCompressionName(args.fileName),
            isDir: false,
            size: format == ArchiveFormat.gzip ? gzipIsize(bytes) : 0,
            compressedSize: bytes.length,
          ),
        ]);
      case ArchiveFormat.unknown:
        return const ArchiveListing(format: ArchiveFormat.unknown, failed: true);
    }
  } catch (_) {
    return ArchiveListing(format: format, failed: true);
  }
}

List<ArchiveEntryInfo> _listZip(Uint8List bytes) {
  final decoder = ZipDecoder();
  final archive = decoder.decodeBytes(bytes);
  final headers = <String, ZipFileHeader>{
    for (final h in decoder.directory.fileHeaders) h.filename: h,
  };
  final out = <ArchiveEntryInfo>[];
  for (final f in archive.files) {
    final path = normalizeEntryPath(f.name);
    if (path.isEmpty || isHiddenEntry(path)) continue;
    final h = headers[f.name];
    out.add(ArchiveEntryInfo(
      path: path,
      isDir: f.isDirectory,
      size: f.size,
      compressedSize: h?.compressedSize,
      modified: f.lastModTime == 0 ? null : _safeZipDate(f),
      encrypted: h != null && (h.generalPurposeBitFlag & 1) != 0,
    ));
  }
  return out;
}

DateTime? _safeZipDate(ArchiveFile f) {
  try {
    final d = f.lastModDateTime;
    return d.year < 1981 || d.month == 0 || d.day == 0 ? null : d;
  } catch (_) {
    return null;
  }
}

List<ArchiveEntryInfo> _listTar(Archive archive) {
  final out = <ArchiveEntryInfo>[];
  for (final f in archive.files) {
    final path = normalizeEntryPath(f.name);
    if (path.isEmpty || isHiddenEntry(path)) continue;
    out.add(ArchiveEntryInfo(
      path: path,
      isDir: f.isDirectory,
      size: f.size,
      modified: _tarTime(f.lastModTime),
    ));
  }
  return out;
}

Future<ArchiveListing> listArchiveAsync(Uint8List bytes, String fileName) {
  final args = (bytes: bytes, fileName: fileName);
  if (bytes.length > 128 * 1024) return compute(listArchive, args);
  return Future.value(listArchive(args));
}

/// Decompresses one entry, with the size and ratio guards. Runnable in an
/// isolate. [entryPath] is a normalised path from [listArchive].
ArchiveExtractResult extractEntry(
    ({Uint8List bytes, String fileName, String entryPath}) args) {
  final bytes = args.bytes;
  final format = sniffArchiveFormat(bytes, args.fileName);
  try {
    switch (format) {
      case ArchiveFormat.zip:
        final decoder = ZipDecoder();
        final archive = decoder.decodeBytes(bytes);
        for (final f in archive.files) {
          if (normalizeEntryPath(f.name) != args.entryPath) continue;
          ZipFileHeader? h;
          for (final x in decoder.directory.fileHeaders) {
            if (x.filename == f.name) h = x;
          }
          if (h != null && (h.generalPurposeBitFlag & 1) != 0) {
            return const ArchiveExtractResult(error: ArchiveExtractError.encrypted);
          }
          final guard = _guard(f.size, h?.compressedSize);
          if (guard != null) return ArchiveExtractResult(error: guard);
          final data = f.readBytes();
          if (data == null) {
            return const ArchiveExtractResult(error: ArchiveExtractError.failed);
          }
          if (data.length > kArchiveMaxEntryBytes) {
            return const ArchiveExtractResult(error: ArchiveExtractError.tooBig);
          }
          return ArchiveExtractResult(bytes: data);
        }
        return const ArchiveExtractResult(error: ArchiveExtractError.failed);
      case ArchiveFormat.tar:
        return _fromTar(TarDecoder().decodeBytes(bytes), args.entryPath);
      case ArchiveFormat.gzip:
      case ArchiveFormat.bzip2:
      case ArchiveFormat.xz:
        if (wrapsTar(args.fileName)) {
          if (_listingTooRisky(bytes, format)) {
            return const ArchiveExtractResult(error: ArchiveExtractError.bomb);
          }
          return _fromTar(
              TarDecoder().decodeBytes(_inflateWrapped(bytes, format)!),
              args.entryPath);
        }
        if (format == ArchiveFormat.gzip) {
          final guard = _guard(gzipIsize(bytes), bytes.length);
          if (guard != null) return ArchiveExtractResult(error: guard);
        } else if (bytes.length > 20 * 1024 * 1024) {
          return const ArchiveExtractResult(error: ArchiveExtractError.bomb);
        }
        final data = _inflateWrapped(bytes, format)!;
        if (data.length > kArchiveMaxEntryBytes) {
          return const ArchiveExtractResult(error: ArchiveExtractError.tooBig);
        }
        return ArchiveExtractResult(bytes: data);
      case ArchiveFormat.unknown:
        return const ArchiveExtractResult(error: ArchiveExtractError.failed);
    }
  } catch (_) {
    return const ArchiveExtractResult(error: ArchiveExtractError.failed);
  }
}

ArchiveExtractError? _guard(int size, int? compressed) {
  if (size > kArchiveMaxEntryBytes) return ArchiveExtractError.tooBig;
  if (compressed != null &&
      size > kArchiveBombFloor &&
      size / (compressed == 0 ? 1 : compressed) > kArchiveMaxRatio) {
    return ArchiveExtractError.bomb;
  }
  return null;
}

ArchiveExtractResult _fromTar(Archive archive, String entryPath) {
  for (final f in archive.files) {
    if (normalizeEntryPath(f.name) != entryPath) continue;
    if (f.size > kArchiveMaxEntryBytes) {
      return const ArchiveExtractResult(error: ArchiveExtractError.tooBig);
    }
    final data = f.readBytes();
    if (data == null) {
      return const ArchiveExtractResult(error: ArchiveExtractError.failed);
    }
    return ArchiveExtractResult(bytes: data);
  }
  return const ArchiveExtractResult(error: ArchiveExtractError.failed);
}

Future<ArchiveExtractResult> extractEntryAsync(
    Uint8List bytes, String fileName, String entryPath) {
  return compute(extractEntry,
      (bytes: bytes, fileName: fileName, entryPath: entryPath));
}

// ------------------------------------------------------------------ folders

/// The archive as folders: every entry's parent directories exist whether or
/// not the archive listed them (most zips do not).
class ArchiveDir {
  ArchiveDir(this.path);

  final String path;
  final Map<String, ArchiveDir> dirs = {};
  final List<ArchiveEntryInfo> files = [];

  int get itemCount => dirs.length + files.length;

  ArchiveDir? dirAt(List<String> parts) {
    var d = this;
    for (final p in parts) {
      final n = d.dirs[p];
      if (n == null) return null;
      d = n;
    }
    return d;
  }
}

ArchiveDir buildArchiveTree(List<ArchiveEntryInfo> entries) {
  final root = ArchiveDir('');
  for (final e in entries) {
    final parts = e.path.split('/');
    var d = root;
    final dirParts = e.isDir ? parts : parts.sublist(0, parts.length - 1);
    for (final p in dirParts) {
      d = d.dirs.putIfAbsent(p, () => ArchiveDir(d.path.isEmpty ? p : '${d.path}/$p'));
    }
    if (!e.isDir) d.files.add(e);
  }
  return root;
}
