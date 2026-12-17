import 'package:pdfrx/pdfrx.dart';

/// One visible line of the contents sheet.
class OutlineRow {
  const OutlineRow({
    required this.node,
    required this.path,
    required this.depth,
    required this.expanded,
  });

  final PdfOutlineNode node;

  /// Stable id of the node in the tree ("0.2.1"), the key of the expanded set.
  final String path;
  final int depth;
  final bool expanded;

  bool get hasChildren => node.children.isNotEmpty;
}

/// Flattens an outline tree into the rows currently visible: a node's
/// children only appear while its [OutlineRow.path] is in [expanded].
///
/// Flat rows (rather than nested widgets) let the sheet use one lazy
/// `ListView.builder`, which matters for the 2000-entry outlines big manuals
/// carry.
List<OutlineRow> flattenOutline(
  List<PdfOutlineNode> nodes,
  Set<String> expanded,
) {
  final rows = <OutlineRow>[];
  void walk(List<PdfOutlineNode> level, String prefix, int depth) {
    for (var i = 0; i < level.length; i++) {
      final path = prefix.isEmpty ? '$i' : '$prefix.$i';
      final node = level[i];
      final open = expanded.contains(path);
      rows.add(OutlineRow(node: node, path: path, depth: depth, expanded: open));
      if (open) walk(node.children, path, depth + 1);
    }
  }

  walk(nodes, '', 0);
  return rows;
}

/// Where a scrubber drag at [dy] (pixels from the track's top) lands, as a
/// 0..1 fraction of the scroll range, for a thumb of [thumb] pixels on a
/// track of [track] pixels. The thumb centre follows the finger.
double scrubFraction(double dy, double track, double thumb) {
  final range = track - thumb;
  if (range <= 0) return 0;
  return ((dy - thumb / 2) / range).clamp(0.0, 1.0);
}
