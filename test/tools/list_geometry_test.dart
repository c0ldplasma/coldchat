import 'package:coldchat/tools/list_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 500 high, with 100 covered at the start and 50 at the end.
  bool onScreen(double start, double extent) =>
      isItemOnScreen(start: start, extent: extent, viewport: 500.0, coveredStart: 100.0, coveredEnd: 50.0);

  test('an item is on screen when its middle is uncovered', () {
    expect(onScreen(200.0, 20.0), isTrue);
    expect(onScreen(95.0, 20.0), isTrue);
    expect(onScreen(80.0, 20.0), isFalse);
    expect(onScreen(435.0, 20.0), isTrue);
    expect(onScreen(445.0, 20.0), isFalse);
    expect(onScreen(-300.0, 20.0), isFalse);
    expect(onScreen(600.0, 20.0), isFalse);
  });

  test('an item taller than the screen is on screen with its middle', () {
    expect(onScreen(-300.0, 1200.0), isTrue);
    expect(onScreen(0.0, 1200.0), isFalse);
  });
}
