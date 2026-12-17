import 'dart:typed_data';

import '../backend/chat_api.dart';
import '../media/document_saver.dart';
import '../models/chat_message.dart';

/// Where the file viewer's bytes come from, plus what is known about them
/// before they arrive.
///
/// Two shapes: a chat attachment ([ViewerSource.attachment], fetched through
/// [DocumentSaver.fetchBytes] and so through the on-disk document cache), and
/// bytes already in memory ([ViewerSource.memory]) — an entry opened from
/// inside an archive, or an edited copy.
class ViewerSource {
  const ViewerSource._({
    required this.fileName,
    required this.mimeType,
    required this.size,
    required Future<Uint8List> Function() load,
    this.api,
    this.storageId,
    this.message,
  }) : _load = load;

  factory ViewerSource.attachment({
    required ChatApi api,
    required String storageId,
    required String fileName,
    String? mimeType,
    int? size,
    ChatMessage? message,
  }) =>
      ViewerSource._(
        fileName: fileName,
        mimeType: mimeType,
        size: size,
        api: api,
        storageId: storageId,
        message: message,
        load: () => DocumentSaver.fetchBytes(
            api: api, storageId: storageId, fileName: fileName),
      );

  factory ViewerSource.memory(
    Uint8List bytes, {
    required String fileName,
    String? mimeType,
  }) =>
      ViewerSource._(
        fileName: fileName,
        mimeType: mimeType,
        size: bytes.length,
        load: () async => bytes,
      );

  final String fileName;
  final String? mimeType;

  /// Byte size when known up front (the message carries it), for the
  /// loading state's subtitle.
  final int? size;

  final Future<Uint8List> Function() _load;

  /// Set for a chat attachment only.
  final ChatApi? api;
  final String? storageId;
  final ChatMessage? message;

  Future<Uint8List> load() => _load();
}
