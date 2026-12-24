import 'package:coldchat/irc/message.dart' as irc;
import 'package:coldchat/tmi/channel/channel.dart';
import 'package:coldchat/tmi/channel/message_jump.dart';
import 'package:coldchat/tmi/channel/messages/channel_message_chat.dart';
import 'package:flutter_test/flutter_test.dart';

import '../client/fake_client.dart';

ChannelMessageChat _message(String id, Channel channel) => ChannelMessageChat(
  message: irc.Message.fromEvent(
    '@display-name=Ronni;id=$id;user-id=1337 :ronni!ronni@ronni.tmi.twitch.tv PRIVMSG ${channel.name} :hi',
  ),
  dateTime: DateTime(2026, 11, 20),
  channel: channel,
);

void main() {
  late FakeClient client;
  late Channel channel;
  late List<String> focused;

  setUp(() {
    client = FakeClient();
    channel = Channel(client: client, name: '#a');
    (client.channels as FakeChannels).show([channel]);
    focused = [];
    client.channelFocusRequests.listen(focused.add);
    addTearDown(channel.close);
    addTearDown(client.closeFocusRequests);
    addTearDown(client.whispers.close);
  });

  test('a loaded message is asked for and its channel shown', () async {
    final message = _message('1', channel);
    channel.channelMessages.add(message);

    expect(jumpToMessage(client, message), MessageJumpResult.found);
    await pumpEventQueue();
    expect(channel.messageJump.state, same(message));
    expect(focused, ['#a']);
  });

  test('after leaving and joining again, the message with the same id is asked for', () {
    final before = Channel(client: client, name: '#a');
    addTearDown(before.close);
    final loaded = _message('1', channel);
    channel.channelMessages.add(loaded);

    expect(jumpToMessage(client, _message('1', before)), MessageJumpResult.found);
    expect(channel.messageJump.state, same(loaded));
  });

  test('for a message no longer loaded, only the channel is shown', () async {
    expect(jumpToMessage(client, _message('1', channel)), MessageJumpResult.messageGone);
    await pumpEventQueue();
    expect(channel.messageJump.state, isNull);
    expect(focused, ['#a']);
  });

  test('for a channel left since, nothing happens', () async {
    final left = Channel(client: client, name: '#left');
    addTearDown(left.close);

    expect(jumpToMessage(client, _message('1', left)), MessageJumpResult.channelClosed);
    await pumpEventQueue();
    expect(focused, isEmpty);
  });

  test('done keeps a request made in the meantime', () {
    final first = _message('1', channel);
    final second = _message('2', channel);
    channel.messageJump
      ..request(first)
      ..request(second)
      ..done(first);
    expect(channel.messageJump.state, same(second));
    channel.messageJump.done(second);
    expect(channel.messageJump.state, isNull);
  });
}
