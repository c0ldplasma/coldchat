import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The part of the list scrolled by [position] that holds the items built right now.
RenderSliverMultiBoxAdaptor? builtListItems(ScrollPosition position) =>
    _findList(position.context.storageContext.findRenderObject());

RenderSliverMultiBoxAdaptor? _findList(RenderObject? root) {
  if (root is RenderSliverMultiBoxAdaptor?) return root;
  RenderSliverMultiBoxAdaptor? found;
  root.visitChildren((child) => found ??= _findList(child));
  return found;
}

/// Whether a list item counts as on screen: its middle is in the part of the [viewport] nothing covers.
///
/// [start] is how far the item starts from the edge the list grows from (the bottom, for the chat's reversed list);
/// [coveredStart] and [coveredEnd] are covered at that edge and at the opposite one.
bool isItemOnScreen({
  required double start,
  required double extent,
  required double viewport,
  double coveredStart = 0.0,
  double coveredEnd = 0.0,
}) {
  final middle = start + extent / 2;
  return middle >= coveredStart && middle <= viewport - coveredEnd;
}
