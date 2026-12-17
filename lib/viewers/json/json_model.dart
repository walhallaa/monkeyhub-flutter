import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Above this the decode + parse runs in an isolate.
const int kJsonComputeThreshold = 64 * 1024;

/// What the isolate hands back: either the parsed [value] (and the
/// pretty-printed [pretty] source) or where parsing failed. [text] is always
/// the decoded raw text, so a failed file can still be shown as source.
class JsonParseResult {
  const JsonParseResult({
    required this.text,
    this.value,
    this.pretty,
    this.message,
    this.line = 0,
    this.column = 0,
  });

  final String text;
  final Object? value;
  final String? pretty;
  final String? message;
  final int line;
  final int column;

  bool get ok => message == null;
}

/// Decode, parse and pretty-print: runnable in an isolate. Tolerates the
/// `.jsonc` / `.json5` habits that a strict parser chokes on (comments,
/// trailing commas) by retrying once on a cleaned copy.
JsonParseResult parseJsonBytes(({Uint8List bytes, String fileName}) args) {
  var text = utf8.decode(args.bytes, allowMalformed: true);
  if (text.startsWith('\uFEFF')) text = text.substring(1);
  try {
    return _ok(text, jsonDecode(text));
  } on FormatException catch (first) {
    final cleaned = stripJsonComments(text);
    if (cleaned != text) {
      try {
        return _ok(text, jsonDecode(cleaned));
      } on FormatException {
        // Report the original error, against the user's own text.
      }
    }
    return _fail(text, first);
  }
}

JsonParseResult _ok(String text, Object? value) => JsonParseResult(
      text: text,
      value: value,
      pretty: const JsonEncoder.withIndent('  ').convert(value),
    );

JsonParseResult _fail(String text, FormatException e) {
  final offset = (e.offset ?? 0).clamp(0, text.length);
  var line = 1, col = 1;
  for (var i = 0; i < offset; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      line++;
      col = 1;
    } else {
      col++;
    }
  }
  // dart:convert appends "(at line 1, character 5)" and a source excerpt;
  // the location is shown separately and localized, so keep the first clause.
  var msg = e.message.split('\n').first;
  msg = msg.replaceAll(RegExp(r'\s*\(at [^)]*\)'), '').trim();
  if (msg.isEmpty) msg = 'Invalid JSON';
  return JsonParseResult(text: text, message: msg, line: line, column: col);
}

Future<JsonParseResult> parseJsonAsync(Uint8List bytes, String fileName) {
  final args = (bytes: bytes, fileName: fileName);
  if (bytes.length > kJsonComputeThreshold) {
    return compute(parseJsonBytes, args);
  }
  return Future.value(parseJsonBytes(args));
}

/// Removes `//` and `/* */` comments and trailing commas outside strings.
String stripJsonComments(String s) {
  final out = StringBuffer();
  var i = 0;
  final n = s.length;
  while (i < n) {
    final c = s[i];
    if (c == '"') {
      final start = i++;
      while (i < n && s[i] != '"') {
        if (s[i] == r'\') i++;
        i++;
      }
      i = i < n ? i + 1 : n;
      out.write(s.substring(start, i));
    } else if (c == '/' && i + 1 < n && s[i + 1] == '/') {
      while (i < n && s[i] != '\n') {
        i++;
      }
    } else if (c == '/' && i + 1 < n && s[i + 1] == '*') {
      i += 2;
      while (i + 1 < n && !(s[i] == '*' && s[i + 1] == '/')) {
        i++;
      }
      i = i + 2 < n ? i + 2 : n;
    } else {
      out.write(c);
      i++;
    }
  }
  return out.toString().replaceAllMapped(
      RegExp(r',(\s*[}\]])'), (m) => m.group(1)!);
}

/// One node of the tree. Children are created the first time a container is
/// expanded (or searched), so a 100k-node document costs nothing until
/// someone opens it.
class JsonNode {
  JsonNode(this.value, this.parent, this.key, this.depth);

  final Object? value;
  final JsonNode? parent;

  /// A `String` for an object member, an `int` for an array element, null at
  /// the root.
  final Object? key;
  final int depth;

  bool expanded = false;

  /// Search highlight, owned by the find controller.
  bool matched = false;

  List<JsonNode>? _children;

  bool get isContainer => value is Map || value is List;
  int get count => switch (value) {
        final Map m => m.length,
        final List l => l.length,
        _ => 0,
      };

  List<JsonNode> get children {
    final cached = _children;
    if (cached != null) return cached;
    final v = value;
    final out = <JsonNode>[];
    if (v is Map) {
      for (final e in v.entries) {
        out.add(JsonNode(e.value, this, e.key, depth + 1));
      }
    } else if (v is List) {
      for (var i = 0; i < v.length; i++) {
        out.add(JsonNode(v[i], this, i, depth + 1));
      }
    }
    return _children = out;
  }

  /// `$.items[0].name`, with `["odd key"]` for keys that are not identifiers.
  String get path {
    final parts = <String>[];
    for (JsonNode? n = this; n != null && n.parent != null; n = n.parent) {
      final k = n.key;
      if (k is int) {
        parts.add('[$k]');
      } else if (RegExp(r'^[A-Za-z_$][\w$]*$').hasMatch('$k')) {
        parts.add('.$k');
      } else {
        parts.add('[${jsonEncode(k)}]');
      }
    }
    return '\$${parts.reversed.join()}';
  }

  /// The value as text: a scalar bare (strings unquoted), a container as
  /// pretty JSON.
  String get copyText => switch (value) {
        final String s => s,
        final Map _ || final List _ =>
          const JsonEncoder.withIndent('  ').convert(value),
        _ => jsonEncode(value),
      };

  /// Depth-first, only through expanded containers.
  void flattenVisible(List<JsonNode> out) {
    out.add(this);
    if (isContainer && expanded) {
      for (final c in children) {
        c.flattenVisible(out);
      }
    }
  }

  void setExpandedDeep(bool open) {
    if (!isContainer) return;
    expanded = open;
    if (open || _children != null) {
      for (final c in children) {
        c.setExpandedDeep(open);
      }
    }
  }
}
