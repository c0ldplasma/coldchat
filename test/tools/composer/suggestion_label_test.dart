import 'package:coldchat/tools/composer/suggestion_label.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shows the display name when it is the login in another case', () {
    expect(chatterPillLabel(displayName: 'Ronni', login: 'ronni'), 'Ronni');
  });

  test('adds the login to a display name in another script or spelling', () {
    expect(chatterPillLabel(displayName: '日本語', login: 'nihongo'), '日本語 · nihongo');
  });

  test('falls back to the login without a display name', () {
    expect(chatterPillLabel(displayName: null, login: 'ronni'), 'ronni');
    expect(chatterPillLabel(displayName: '', login: 'ronni'), 'ronni');
  });
}
