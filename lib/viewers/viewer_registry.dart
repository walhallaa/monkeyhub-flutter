import 'package:flutter/widgets.dart';

import 'archive/archive_body.dart';
import 'json/json_body.dart';
import 'pdf/pdf_body.dart';
import 'sheet/sheet_body.dart';
import 'text/markdown_body.dart';
import 'text/text_body.dart';
import 'viewer_controller.dart';
import 'viewer_kind.dart';

/// The one place a [ViewerKind] becomes a widget. [ViewerKind.image] and
/// [ViewerKind.external] never get here: the shell routes those to the photo
/// viewer and the "can't preview" panel / OS previewer before building.
Widget buildViewerBody(ViewerBodyContext ctx) {
  switch (ctx.kind) {
    case ViewerKind.pdf:
      return PdfBody(ctx: ctx);
    case ViewerKind.markdown:
      return MarkdownBody(ctx: ctx);
    case ViewerKind.code:
    case ViewerKind.text:
      return TextBody(ctx: ctx);
    case ViewerKind.sheet:
      return SheetBody(ctx: ctx);
    case ViewerKind.json:
      return JsonBody(ctx: ctx);
    case ViewerKind.archive:
      return ArchiveBody(ctx: ctx);
    case ViewerKind.image:
    case ViewerKind.external:
      throw StateError('${ctx.kind} has no in-viewer body');
  }
}
