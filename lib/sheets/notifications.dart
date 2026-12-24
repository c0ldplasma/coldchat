import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/notifications_cubit.dart';
import '../l10n/app_localizations.dart';
import '../theme/coldchat_theme.dart';
import '../tmi/channel/message_jump.dart';
import '../tmi/channel/messages/channel_message_chat.dart';
import '../tmi/client/client.dart';
import '../tools/clock_time.dart';
import '../widgets/chat_message.dart';
import 'components/modal_header.dart';

/// The bell's list: the mentions of the last days, newest first. Tells the [NotificationsCubit] while it's open, which
/// makes everything in it read.
class NotificationsModal extends StatefulWidget {
  const NotificationsModal({super.key});

  @override
  State<NotificationsModal> createState() => _NotificationsModalState();
}

class _NotificationsModalState extends State<NotificationsModal> {
  late final NotificationsCubit _notifications = context.read<NotificationsCubit>();

  @override
  void initState() {
    super.initState();
    _notifications.listOpened();
  }

  @override
  void dispose() {
    _notifications.listClosed();
    super.dispose();
  }

  /// Closes the sheet and shows [message] in its channel's chat, or says why it can't.
  void _open(ChannelMessageChat message) {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final client = context.read<Client>();
    Navigator.of(context).popUntil((route) => route.isFirst);
    final hint = switch (jumpToMessage(client, message)) {
      MessageJumpResult.found => null,
      MessageJumpResult.messageGone => l10n.mentionTooOld,
      MessageJumpResult.channelClosed => l10n.mentionChannelClosed(message.channelName ?? ''),
    };
    if (hint == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(hint)));
  }

  Future<void> _confirmClear() async {
    final l10n = AppLocalizations.of(context);
    final error = Theme.of(context).colorScheme.error;
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.clearMentionsTitle),
        content: Text(l10n.clearMentionsDescription),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: error),
            child: Text(l10n.clearAll),
          ),
        ],
      ),
    );
    if (clear == true) _notifications.clear();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<NotificationsCubit, NotificationsCubitState>(
    builder: (context, state) {
      final l10n = AppLocalizations.of(context);
      return ListView(
        shrinkWrap: true,
        children: [
          ModalHeader(
            title: l10n.notifications,
            trailing: state.mentions.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.clearAll,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _confirmClear,
                  ),
          ),
          if (state.mentions.isEmpty) ...[
            const SizedBox(height: 16.0),
            const Center(child: Icon(Icons.info_outline)),
            const SizedBox(height: 6.0),
            Center(child: Text(l10n.noNotifications)),
            const SizedBox(height: 16.0),
          ],
          for (final mention in state.mentions.reversed)
            _MentionEntry(
              key: ValueKey(mention.message.id),
              mention: mention,
              onTap: () => _open(mention.message),
            ),
        ],
      );
    },
  );
}

/// A mention under the name of its channel, with a dot if it's new.
class _MentionEntry extends StatelessWidget {
  final Mention mention;
  final VoidCallback onTap;

  const _MentionEntry({super.key, required this.mention, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final message = mention.message;
    final channel = (message.channelName ?? '').replaceFirst('#', '');
    final day = dayUnlessToday(message.dateTime, MaterialLocalizations.of(context), now: DateTime.now());
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0),
              child: Row(
                children: [
                  if (mention.isNew) ...[
                    const DecoratedBox(
                      decoration: BoxDecoration(color: ChatColors.unread, shape: BoxShape.circle),
                      child: SizedBox.square(dimension: 8.0),
                    ),
                    const SizedBox(width: 6.0),
                  ],
                  Expanded(
                    child: Text(
                      day == null ? channel : '$channel · $day',
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: ChatColors.of(context).muted),
                    ),
                  ),
                ],
              ),
            ),
            ChatMessage(message: message, renderMentions: false, onTap: onTap),
          ],
        ),
      ),
    );
  }
}
