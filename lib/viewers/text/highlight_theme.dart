import 'package:flutter/painting.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/clojure.dart';
import 'package:re_highlight/languages/cmake.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/csharp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/dockerfile.dart';
import 'package:re_highlight/languages/dos.dart';
import 'package:re_highlight/languages/elixir.dart';
import 'package:re_highlight/languages/erlang.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/gradle.dart';
import 'package:re_highlight/languages/graphql.dart';
import 'package:re_highlight/languages/groovy.dart';
import 'package:re_highlight/languages/haskell.dart';
import 'package:re_highlight/languages/ini.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/latex.dart';
import 'package:re_highlight/languages/less.dart';
import 'package:re_highlight/languages/lua.dart';
import 'package:re_highlight/languages/makefile.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/nim.dart';
import 'package:re_highlight/languages/objectivec.dart';
import 'package:re_highlight/languages/perl.dart';
import 'package:re_highlight/languages/php.dart';
import 'package:re_highlight/languages/powershell.dart';
import 'package:re_highlight/languages/properties.dart';
import 'package:re_highlight/languages/protobuf.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/r.dart';
import 'package:re_highlight/languages/ruby.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/scala.dart';
import 'package:re_highlight/languages/scss.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:re_highlight/styles/github-dark.dart';
import 'package:re_highlight/styles/github.dart';

/// The highlight.js language object for an id from `codeLanguageFor`, or
/// null (render plain). Also accepts the common fence aliases a markdown
/// author types (` ```js `, ` ```sh `, ` ```py `).
///
/// A switch of explicit imports rather than `languages/all.dart`: the whole
/// bundle is ~190 grammars, this is the ~45 the viewer can ever ask for.
/// Each grammar is a lazily initialised top-level `final`, so a grammar is
/// only compiled the first time a file of that language is opened.
Mode? highlightModeFor(String? id) {
  switch (_alias(id)) {
    case 'bash':
      return langBash;
    case 'c':
      return langC;
    case 'clojure':
      return langClojure;
    case 'cmake':
      return langCmake;
    case 'cpp':
      return langCpp;
    case 'csharp':
      return langCsharp;
    case 'css':
      return langCss;
    case 'dart':
      return langDart;
    case 'dockerfile':
      return langDockerfile;
    case 'dos':
      return langDos;
    case 'elixir':
      return langElixir;
    case 'erlang':
      return langErlang;
    case 'go':
      return langGo;
    case 'gradle':
      return langGradle;
    case 'graphql':
      return langGraphql;
    case 'groovy':
      return langGroovy;
    case 'haskell':
      return langHaskell;
    case 'ini':
      return langIni;
    case 'java':
      return langJava;
    case 'javascript':
      return langJavascript;
    case 'kotlin':
      return langKotlin;
    case 'latex':
      return langLatex;
    case 'less':
      return langLess;
    case 'lua':
      return langLua;
    case 'makefile':
      return langMakefile;
    case 'markdown':
      return langMarkdown;
    case 'nim':
      return langNim;
    case 'objectivec':
      return langObjectivec;
    case 'perl':
      return langPerl;
    case 'php':
      return langPhp;
    case 'powershell':
      return langPowershell;
    case 'properties':
      return langProperties;
    case 'protobuf':
      return langProtobuf;
    case 'python':
      return langPython;
    case 'r':
      return langR;
    case 'ruby':
      return langRuby;
    case 'rust':
      return langRust;
    case 'scala':
      return langScala;
    case 'scss':
      return langScss;
    case 'sql':
      return langSql;
    case 'swift':
      return langSwift;
    case 'typescript':
      return langTypescript;
    case 'xml':
      return langXml;
    case 'yaml':
      return langYaml;
  }
  return null;
}

String? _alias(String? id) {
  if (id == null) return null;
  final l = id.toLowerCase();
  const aliases = {
    'js': 'javascript', 'jsx': 'javascript', 'ts': 'typescript',
    'tsx': 'typescript', 'py': 'python', 'rb': 'ruby', 'sh': 'bash',
    'shell': 'bash', 'zsh': 'bash', 'html': 'xml', 'svg': 'xml',
    'yml': 'yaml', 'toml': 'ini', 'md': 'markdown', 'kt': 'kotlin',
    'rs': 'rust', 'cs': 'csharp', 'objc': 'objectivec', 'ps1': 'powershell',
    'golang': 'go', 'docker': 'dockerfile', 'tex': 'latex', 'c++': 'cpp',
    'h': 'cpp', 'bat': 'dos', 'cmd': 'dos', 'proto': 'protobuf',
  };
  return aliases[l] ?? l;
}

/// The colour set for syntax highlighting, GitHub's own light and dark
/// palettes.
///
/// Content colours, not chrome: a code theme is judged by whether it looks
/// like code people recognise, so it is a fixed pair chosen by
/// `theme.isLight` rather than derived from the app palette (which would
/// turn `keyword` and `string` into two shades of the same accent). The
/// background and base ink come from the app theme instead: [root] is
/// stripped of GitHub's own background so the viewer's surface shows through.
Map<String, TextStyle> highlightPalette({required bool isLight, required Color ink}) {
  final base = isLight ? githubTheme : githubDarkTheme;
  return {
    ...base,
    'root': TextStyle(color: ink),
  };
}

/// The `CodeHighlightTheme` for [languageId], or null when the file has no
/// grammar (plain monospace).
///
/// Highlighting runs in re_editor's own isolate; [maxSize] is raised from
/// its 4 MB default so a 5 MB source file still colours (it paints plain
/// text first and the colours arrive when the isolate is done).
CodeHighlightTheme? codeHighlightThemeFor(
  String? languageId, {
  required bool isLight,
  required Color ink,
}) {
  final mode = highlightModeFor(languageId);
  if (mode == null) return null;
  return CodeHighlightTheme(
    languages: {
      _alias(languageId)!: CodeHighlightThemeMode(
        mode: mode,
        maxSize: 6 * 1024 * 1024,
      ),
    },
    theme: highlightPalette(isLight: isLight, ink: ink),
  );
}

/// A highlighted [TextSpan] for a code block in rendered markdown, built
/// synchronously (fenced blocks are small; a whole-file highlight goes
/// through the editor's isolate instead). Null when there is no grammar.
TextSpan? highlightSpan(
  String code,
  String? languageId, {
  required TextStyle base,
  required bool isLight,
}) {
  final id = _alias(languageId);
  final mode = highlightModeFor(id);
  if (mode == null || code.length > 20000) return null;
  try {
    final hl = Highlight()..registerLanguage(id!, mode);
    final result = hl.highlight(code: code, language: id);
    final renderer = TextSpanRenderer(
      base,
      highlightPalette(isLight: isLight, ink: base.color ?? const Color(0xFF000000)),
    );
    result.render(renderer);
    return renderer.span;
  } catch (_) {
    return null;
  }
}
