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
      // The header stays put; only the mentions below it scroll when they don't fit.
      return Column(
        mainAxisSize: MainAxisSize.min,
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
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                if (state.mentions.isEmpty) ...[
                  const SizedBox(height: 16.0),
                  const Center(child: Icon(Icons.info_outline)),
                  const SizedBox(height: 6.0),
                  Center(child: Text(l10n.noNotifications)),
                  const SizedBox(height: 16.0),
                ],
                for (final (index, section) in mentionSections(state.mentions).indexed) ...[
                  _ChannelTitle(channelName: section.first.message.channelName ?? '', first: index == 0),
                  for (final mention in section)
                    // Laid out like in the chat, with the same spacing.
                    ChatMessage(
                      key: ValueKey(mention.message.id),
                      message: mention.message,
                      renderMentions: false,
                      showDay: true,
                      showDot: mention.isNew,
                      onTap: () => _open(mention.message),
                    ),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// The channel the mentions below it are from.
class _ChannelTitle extends StatelessWidget {
  final String channelName;

  /// The first one is right below the sheet's header, which has enough space around it already.
  final bool first;

  const _ChannelTitle({required this.channelName, required this.first});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(12.0, first ? 0.0 : 12.0, 12.0, 2.0),
    child: Text(
      channelName.replaceFirst('#', ''),
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: ChatColors.of(context).muted),
    ),
  );
}
