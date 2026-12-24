import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/notifications_cubit.dart';
import '../l10n/app_localizations.dart';
import '../theme/coldchat_theme.dart';
import '../tmi/channel/message_jump.dart';
import '../tmi/channel/messages/channel_message_chat.dart';
import '../tmi/client/client.dart';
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
          for (final section in mentionSections(state.mentions)) ...[
            _ChannelTitle(channelName: section.first.message.channelName ?? ''),
            for (final mention in section)
              _MentionEntry(
                key: ValueKey(mention.message.id),
                mention: mention,
                onTap: () => _open(mention.message),
              ),
          ],
        ],
      );
    },
  );
}

/// The channel the mentions below it are from.
class _ChannelTitle extends StatelessWidget {
  final String channelName;

  const _ChannelTitle({required this.channelName});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12.0, 12.0, 12.0, 2.0),
    child: Text(
      channelName.replaceFirst('#', ''),
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: ChatColors.of(context).muted),
    ),
  );
}

/// A mention, with a dot in front if it's new.
class _MentionEntry extends StatelessWidget {
  final Mention mention;
  final VoidCallback onTap;

  const _MentionEntry({super.key, required this.mention, required this.onTap});

  @override
  Widget build(BuildContext context) => Stack(
    // The message takes the full width, so it can be tapped next to its text too.
    fit: StackFit.passthrough,
    children: [
      ChatMessage(message: mention.message, renderMentions: false, showDay: true, onTap: onTap),
      if (mention.isNew)
        // In the message's side padding, so new and old ones line up.
        const Positioned(
          left: 2.0,
          top: 0.0,
          bottom: 0.0,
          width: 8.0,
          child: IgnorePointer(
            child: Center(
              child: DecoratedBox(
                key: ValueKey('new'),
                decoration: BoxDecoration(color: ChatColors.unread, shape: BoxShape.circle),
                child: SizedBox.square(dimension: 8.0),
              ),
            ),
          ),
        ),
    ],
  );
}
