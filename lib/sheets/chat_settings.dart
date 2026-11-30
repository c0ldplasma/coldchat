import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/modal.dart';
import '../components/tile.dart';
import '../components/toggle.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_localizations.dart';
import 'autocompletion_style.dart';
import 'components/modal_header.dart';

class ChatSettingsModal extends StatelessWidget {
  const ChatSettingsModal({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.read<SettingsRepository>().changes,
    builder: (context, _) {
      final settings = context.read<SettingsRepository>();
      final chatSettings = settings.chatSettings;
      return ListView(
        shrinkWrap: true,
        children: [
          ModalHeader(title: AppLocalizations.of(context).chatSettings),
          Tile(
            title: AppLocalizations.of(context).autocomplete,
            subtitle: autocompletionStyleLabel(AppLocalizations.of(context), chatSettings.autocompletionStyle),
            prefix: const Icon(Icons.auto_awesome_outlined),
            suffix: const Icon(Icons.chevron_right),
            onTap: () => Modal.show(context: context, child: const AutocompletionStyleModal()),
          ),
          // Only matters while anything is suggested.
          if (chatSettings.autocompletionStyle.isOn)
            Tile(
              title: AppLocalizations.of(context).autocompleteUsersWithAt,
              prefix: const Icon(Icons.alternate_email_outlined),
              suffix: Toggle(
                value: chatSettings.userAutocompletionWithAt,
                onChanged: (newValue) {
                  chatSettings.userAutocompletionWithAt = !chatSettings.userAutocompletionWithAt;
                  unawaited(settings.saveChatSettings(chatSettings));
                },
              ),
              onTap: () {
                chatSettings.userAutocompletionWithAt = !chatSettings.userAutocompletionWithAt;
                unawaited(settings.saveChatSettings(chatSettings));
              },
            ),
          Tile(
            title: AppLocalizations.of(context).chatHistory,
            prefix: const Icon(Icons.history),
            suffix: Toggle(value: settings.chatHistory, onChanged: settings.setChatHistory),
            onTap: () => settings.setChatHistory(!settings.chatHistory),
          ),
          Tile(
            title: AppLocalizations.of(context).showImagesFromLinks,
            subtitle: AppLocalizations.of(context).showImagesFromLinksSubtitle,
            prefix: const Icon(Icons.image_outlined),
            suffix: Toggle(
              value: chatSettings.showLinkImages,
              onChanged: (newValue) {
                chatSettings.showLinkImages = !chatSettings.showLinkImages;
                unawaited(settings.saveChatSettings(chatSettings));
              },
            ),
            onTap: () {
              chatSettings.showLinkImages = !chatSettings.showLinkImages;
              unawaited(settings.saveChatSettings(chatSettings));
            },
          ),
        ],
      );
    },
  );
}
