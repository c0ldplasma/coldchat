import 'package:coldchat/data/settings/chat_settings.dart';
import 'package:coldchat/data/settings/emote_suggestions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the saved name, and falls back to compact for a missing or unknown one', () {
    expect(EmoteSuggestions.fromName('compact'), EmoteSuggestions.compact);
    expect(EmoteSuggestions.fromName('off'), EmoteSuggestions.off);
    expect(EmoteSuggestions.fromName('list'), EmoteSuggestions.list);
    expect(EmoteSuggestions.fromName(null), EmoteSuggestions.compact);
    expect(EmoteSuggestions.fromName('grid'), EmoteSuggestions.compact);
  });

  test('only off stops looking up emotes, and only compact lays them out in rows', () {
    expect(EmoteSuggestions.list.suggestsEmotes, isTrue);
    expect(EmoteSuggestions.compact.suggestsEmotes, isTrue);
    expect(EmoteSuggestions.off.suggestsEmotes, isFalse);
    expect(EmoteSuggestions.list.compactLayout, isFalse);
    expect(EmoteSuggestions.compact.compactLayout, isTrue);
    expect(EmoteSuggestions.off.compactLayout, isFalse);
  });

  test('chat settings start compact and save a change by name', () {
    final settings = ChatSettings();
    expect(settings.emoteSuggestions, EmoteSuggestions.compact);
    settings.emoteSuggestions = EmoteSuggestions.list;
    expect(settings.emoteSuggestionsName, 'list');
    expect(settings.emoteSuggestions, EmoteSuggestions.list);
  });
}
