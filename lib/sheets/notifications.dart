import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/notifications_cubit.dart';
import '../l10n/app_localizations.dart';
import '../tmi/channel/message_jump.dart';
import '../tmi/channel/messages/channel_message_chat.dart';
import '../tmi/client/client.dart';
import '../widgets/chat_message.dart';
import 'components/modal_header.dart';

class NotificationsModal extends StatelessWidget {
  const NotificationsModal({super.key});

  /// Closes the sheet and shows [message] in its channel's chat, or says why it can't.
  void _open(BuildContext context, ChannelMessageChat message) {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final client = context.read<Client>();
    Navigator.of(context).popUntil((route) => route.isFirst);
    final hint = switch (jumpToMessage(client, message)) {
      MessageJumpResult.found => null,
      MessageJumpResult.messageGone => l10n.mentionTooOld,
      MessageJumpResult.channelClosed => l10n.mentionChannelClosed(message.channel?.name ?? ''),
    };
    if (hint == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(hint)));
  }

  @override
  Widget build(BuildContext context) {
    context.read<NotificationsCubit>().clearUnreads();
    return BlocBuilder<NotificationsCubit, NotificationsCubitState>(
      builder: (BuildContext context, state) => ListView(
        shrinkWrap: true,
        children: [
          ModalHeader(
            title: AppLocalizations.of(context).notifications,
            trailing: Tooltip(
              message: AppLocalizations.of(context).clearAll,
              child: InkWell(
                onTap: () async {
                  Navigator.of(context).pop();
                  context.read<NotificationsCubit>().clear();
                },
                borderRadius: BorderRadius.circular(24.0),
                child: const SizedBox(
                  width: 40.0,
                  height: 40.0,
                  child: Icon(Icons.clear_all_outlined),
                ),
              ),
            ),
          ),
          if (state.messages.isEmpty) ...[
            const SizedBox(height: 16.0),
            const Center(child: Icon(Icons.info_outline)),
            const SizedBox(height: 6.0),
            Center(
              child: Text(AppLocalizations.of(context).noNotifications),
            ),
            const SizedBox(height: 16.0),
          ],
          ...state.messages.map(
            (e) => ChatMessage(
              message: e,
              renderMentions: false,
              onTap: e is ChannelMessageChat ? () => _open(context, e) : null,
            ),
          ),
        ],
      ),
    );
  }
}
