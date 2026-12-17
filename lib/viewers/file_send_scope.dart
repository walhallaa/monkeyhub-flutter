import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../models/chat_message.dart';

/// Sends a file into the chat this scope covers. Installed by the room
/// screen around its transcript, so a document opened from a bubble can send
/// an edited copy back to the same chat without every bubble layer carrying
/// a callback.
///
/// The file viewer is pushed on the ROOT navigator and so sits outside this
/// scope: the caller reads [maybeOf] before pushing and hands the callback to
/// the viewer. Absent (a viewer opened from somewhere with no chat behind
/// it), "send a copy" simply is not offered.
class FileSendScope extends InheritedWidget {
  const FileSendScope({
    super.key,
    required this.send,
    required super.child,
  });

  final FileSender send;

  static FileSender? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<FileSendScope>()
      ?.send;

  @override
  bool updateShouldNotify(FileSendScope oldWidget) => send != oldWidget.send;
}

/// Puts [bytes] in the chat as a document called [fileName], as a reply to
/// [replyTo] when given: an edited copy answers the file it was made from, so
/// the chat shows what it is a copy of.
typedef FileSender = void Function(
  Uint8List bytes,
  String fileName, {
  ChatMessage? replyTo,
});
