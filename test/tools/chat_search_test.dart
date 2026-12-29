import 'package:coldchat/tools/chat_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool matches(String search) => chatSearchMatches(search, names: ['Ronni', 'Big Bob'], body: 'Hello Chat');

  test('finds a message by its text, the Twitch name or the nickname, ignoring case', () {
    expect(matches('hello'), isTrue);
    expect(matches('RONNI'), isTrue);
    expect(matches('big bob'), isTrue);
    expect(matches('forsen'), isFalse);
  });

  test('a name with a colon finds only messages of that user', () {
    expect(matches('ronni: h'), isTrue);
    expect(matches('bob: h'), isTrue);
    expect(matches('chat:'), isFalse);
  });
}
