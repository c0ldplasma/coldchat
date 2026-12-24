/// Where the item at index [target] of a lazily built list probably starts, in the list's scroll offsets.
///
/// Only the items from [firstIndex] (starting at [firstOffset]) to [lastIndex] (ending at [lastEnd]) are laid out;
/// the ones between them and the target are taken to be as tall as those on average. Scrolling there lays out others,
/// closer to the target, so repeating it gets to the target. [target] is not one of the laid out items.
double estimatedItemOffset({
  required int target,
  required int firstIndex,
  required double firstOffset,
  required int lastIndex,
  required double lastEnd,
}) {
  final average = (lastEnd - firstOffset) / (lastIndex - firstIndex + 1);
  return target < firstIndex
      ? firstOffset - (firstIndex - target) * average
      : lastEnd + (target - lastIndex - 1) * average;
}
