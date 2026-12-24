import 'package:coldchat/tools/list_jump.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Items 10 to 19 are laid out from 1000 to 1200, so 20 high on average.
  double offsetOf(int target) =>
      estimatedItemOffset(target: target, firstIndex: 10, firstOffset: 1000.0, lastIndex: 19, lastEnd: 1200.0);

  test('an item after the laid out ones starts below the last one', () {
    expect(offsetOf(20), 1200.0);
    expect(offsetOf(25), 1300.0);
  });

  test('an item before the laid out ones starts above the first one', () {
    expect(offsetOf(9), 980.0);
    expect(offsetOf(0), 800.0);
  });
}
