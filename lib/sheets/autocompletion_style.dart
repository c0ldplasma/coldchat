import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/tile.dart';
import '../data/repositories/settings_repository.dart';
import '../data/settings/autocompletion_style.dart';
import '../l10n/app_localizations.dart';
import 'components/modal_header.dart';

/// The name of [value] in the user's language.
String autocompletionStyleLabel(AppLocalizations l10n, AutocompletionStyle value) => switch (value) {
  AutocompletionStyle.list => l10n.autocompleteList,
  AutocompletionStyle.compact => l10n.autocompleteCompact,
  AutocompletionStyle.off => l10n.autocompleteOff,
};

/// Settings → Chat → Autocomplete: suggestions as list rows, as compact rows of pills and emotes, or not at all.
class AutocompletionStyleModal extends StatelessWidget {
  const AutocompletionStyleModal({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.read<SettingsRepository>().changes,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context);
      final settings = context.read<SettingsRepository>();
      final chatSettings = settings.chatSettings;
      final selected = chatSettings.autocompletionStyle;
      Tile option(AutocompletionStyle value, IconData icon, {String? subtitle}) => Tile(
        prefix: Icon(icon),
        title: autocompletionStyleLabel(l10n, value),
        subtitle: subtitle,
        onTap: () {
          chatSettings.autocompletionStyle = value;
          unawaited(settings.saveChatSettings(chatSettings));
        },
        suffix: selected == value ? Icon(Icons.check_rounded, color: Theme.of(context).colorScheme.primary) : null,
      );
      return ListView(
        shrinkWrap: true,
        children: [
          ModalHeader(title: l10n.autocomplete),
          option(AutocompletionStyle.list, Icons.view_list_outlined, subtitle: l10n.autocompleteListSubtitle),
          option(AutocompletionStyle.compact, Icons.view_column_outlined, subtitle: l10n.autocompleteCompactSubtitle),
          option(AutocompletionStyle.off, Icons.block_outlined),
        ],
      );
    },
  );
}
