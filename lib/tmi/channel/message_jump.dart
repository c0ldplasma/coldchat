import 'package:bloc/bloc.dart';
import 'package:collection/collection.dart';

import '../client/client.dart';
import 'channel_message.dart';
import 'messages/channel_message_chat.dart';

/// The message a channel's chat should scroll to and flash, if any.
///
/// It stays until the chat view has shown it ([done]), because the view may only be built once the home page has
/// switched to the channel's tab.
class MessageJump extends Cubit<ChannelMessage?> {
  MessageJump() : super(null);

  void request(ChannelMessage message) {
    if (!isClosed) emit(message);
  }

  /// The view has shown [message]. Keeps a request for another message made in the meantime.
  void done(ChannelMessage message) {
    if (!isClosed && identical(state, message)) emit(null);
  }
}

enum MessageJumpResult {
  /// The chat is about to show the message.
  found,

  /// The channel is about to be shown, but it doesn't have the message anymore: it keeps only the newest ones.
  messageGone,

  /// The channel was left since the message; nothing happens.
  channelClosed,
}

/// Switches to the tab of [message]'s channel and has its chat scroll to the message.
///
/// Goes by the channel's name and the message's id: a channel left and joined again is another [Channel] with other
/// message objects.
MessageJumpResult jumpToMessage(Client client, ChannelMessageChat message) {
  final name = message.channel?.name;
  final channel = [...client.channels.state, ...client.whispers.state].firstWhereOrNull((c) => c.name == name);
  if (channel == null) return MessageJumpResult.channelClosed;

  final loaded = channel.channelMessages.state.firstWhereOrNull(
    (m) => identical(m, message) || (m is ChannelMessageChat && message.id.isNotEmpty && m.id == message.id),
  );
  if (loaded != null) channel.messageJump.request(loaded);
  client.focusChannel(channel.name);
  return loaded == null ? MessageJumpResult.messageGone : MessageJumpResult.found;
}
