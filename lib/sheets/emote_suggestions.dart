import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/tile.dart';
import '../data/repositories/settings_repository.dart';
import '../data/settings/emote_suggestions.dart';
import '../l10n/app_localizations.dart';
import 'components/modal_header.dart';

/// The name of [value] in the user's language.
String emoteSuggestionsLabel(AppLocalizations l10n, EmoteSuggestions value) => switch (value) {
  EmoteSuggestions.list => l10n.emoteSuggestionsList,
  EmoteSuggestions.compact => l10n.emoteSuggestionsCompact,
  EmoteSuggestions.off => l10n.emoteSuggestionsOff,
};

/// Settings → Emotes → Emote suggestions: as list rows, as a compact row of images, or not at all.
class EmoteSuggestionsModal extends StatelessWidget {
  const EmoteSuggestionsModal({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.read<SettingsRepository>().changes,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context);
      final settings = context.read<SettingsRepository>();
      final chatSettings = settings.chatSettings;
      final selected = chatSettings.emoteSuggestions;
      Tile option(EmoteSuggestions value, IconData icon, {String? subtitle}) => Tile(
        prefix: Icon(icon),
        title: emoteSuggestionsLabel(l10n, value),
        subtitle: subtitle,
        onTap: () {
          chatSettings.emoteSuggestions = value;
          unawaited(settings.saveChatSettings(chatSettings));
        },
        suffix: selected == value ? Icon(Icons.check_rounded, color: Theme.of(context).colorScheme.primary) : null,
      );
      return ListView(
        shrinkWrap: true,
        children: [
          ModalHeader(title: l10n.emoteSuggestions),
          option(EmoteSuggestions.list, Icons.view_list_outlined, subtitle: l10n.emoteSuggestionsListSubtitle),
          option(EmoteSuggestions.compact, Icons.view_column_outlined, subtitle: l10n.emoteSuggestionsCompactSubtitle),
          option(EmoteSuggestions.off, Icons.block_outlined),
        ],
      );
    },
  );
}
