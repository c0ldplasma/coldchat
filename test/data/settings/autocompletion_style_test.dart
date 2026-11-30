import 'package:coldchat/data/settings/autocompletion_style.dart';
import 'package:coldchat/data/settings/chat_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the saved name, and falls back to compact for a missing or unknown one', () {
    expect(AutocompletionStyle.fromName('compact'), AutocompletionStyle.compact);
    expect(AutocompletionStyle.fromName('off'), AutocompletionStyle.off);
    expect(AutocompletionStyle.fromName('list'), AutocompletionStyle.list);
    expect(AutocompletionStyle.fromName(null), AutocompletionStyle.compact);
    expect(AutocompletionStyle.fromName('grid'), AutocompletionStyle.compact);
  });

  test('only off suggests nothing, and only compact lays the suggestions out in rows', () {
    expect(AutocompletionStyle.list.isOn, isTrue);
    expect(AutocompletionStyle.compact.isOn, isTrue);
    expect(AutocompletionStyle.off.isOn, isFalse);
    expect(AutocompletionStyle.list.compactLayout, isFalse);
    expect(AutocompletionStyle.compact.compactLayout, isTrue);
    expect(AutocompletionStyle.off.compactLayout, isFalse);
  });

  test('chat settings start compact and save a change by name', () {
    final settings = ChatSettings();
    expect(settings.autocompletionStyle, AutocompletionStyle.compact);
    settings.autocompletionStyle = AutocompletionStyle.list;
    expect(settings.autocompletionStyleName, 'list');
    expect(settings.autocompletionStyle, AutocompletionStyle.list);
  });
}
