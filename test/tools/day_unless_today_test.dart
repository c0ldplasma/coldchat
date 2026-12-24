import 'package:coldchat/tools/clock_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only another day is named', () {
    final now = DateTime(2026, 12, 24, 0, 5);
    String? day(DateTime time) => dayUnlessToday(time, const DefaultMaterialLocalizations(), now: now);
    expect(day(DateTime(2026, 12, 24, 0, 1)), isNull);
    expect(day(DateTime(2026, 12, 23, 23, 59)), 'Dec 23');
  });
}
