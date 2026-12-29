import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/modal.dart';
import '../components/tile.dart';
import '../data/repositories/nickname_repository.dart';
import '../l10n/app_localizations.dart';
import 'components/modal_header.dart';
import 'nickname.dart';

/// Settings → Nicknames: every nickname, to change, remove or add one.
class NicknamesModal extends StatelessWidget {
  const NicknamesModal({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.read<NicknameRepository>().changes,
    builder: (context, _) {
      final l10n = AppLocalizations.of(context);
      final repository = context.read<NicknameRepository>();
      return ListView(
        shrinkWrap: true,
        children: [
          ModalHeader(title: l10n.nicknames),
          for (final entry in repository.nicknames)
            Tile(
              onTap: () => Modal.show(
                context: context,
                child: NicknameModal(login: entry.login, userId: entry.userId),
              ),
              prefix: const Icon(Icons.badge_outlined),
              suffix: InkWell(
                borderRadius: BorderRadius.circular(24.0),
                onTap: () => repository.delete(entry),
                child: const Icon(Icons.delete_forever_rounded),
              ),
              title: entry.nickname,
              subtitle: entry.login,
            ),
          Tile(
            onTap: () => Modal.show(context: context, child: const NicknameModal()),
            prefix: const Icon(Icons.add_rounded),
            title: l10n.newNickname,
          ),
        ],
      );
    },
  );
}
