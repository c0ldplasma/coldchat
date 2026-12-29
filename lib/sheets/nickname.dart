import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/separator.dart';
import '../data/repositories/nickname_repository.dart';
import '../l10n/app_localizations.dart';
import '../tmi/client/client.dart';
import '../tmi/client/client_lookups.dart';
import '../tools/channel_ranking.dart';
import 'components/modal_header.dart';

/// Sets, changes or removes the nickname of the user with [login], or of one whose login is entered here without it.
class NicknameModal extends StatefulWidget {
  final String? login;
  final String? userId;

  const NicknameModal({super.key, this.login, this.userId});

  @override
  State<NicknameModal> createState() => _NicknameModalState();
}

class _NicknameModalState extends State<NicknameModal> {
  late final TextEditingController loginController = TextEditingController(text: widget.login);
  late final TextEditingController nicknameController;

  /// Whether there is a nickname that saving an empty field removes.
  late final bool hadNickname;

  @override
  void initState() {
    super.initState();
    final login = widget.login;
    final nickname = login == null
        ? null
        : context.read<NicknameRepository>().nicknameOf(id: widget.userId, login: login);
    hadNickname = nickname != null;
    nicknameController = TextEditingController(text: nickname);
  }

  @override
  void dispose() {
    loginController.dispose();
    nicknameController.dispose();
    super.dispose();
  }

  String get _login => normalizeChannelQuery(loginController.text);

  bool get _canSave => couldBeLogin(_login) && (hadNickname || nicknameController.text.trim().isNotEmpty);

  void _save() {
    if (!_canSave) return;
    final repository = context.read<NicknameRepository>();
    final userId = widget.userId;
    unawaited(
      userId == null
          ? repository.saveByLogin(
              login: _login,
              nickname: nicknameController.text,
              findUserId: context.read<Client>().userIdOf,
            )
          : repository.save(userId: userId, login: _login, nickname: nicknameController.text),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return ListView(
      shrinkWrap: true,
      children: [
        ModalHeader(title: l10n.nickname),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 24.0),
          child: TextField(
            controller: loginController,
            enabled: widget.login == null,
            autofocus: widget.login == null,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: l10n.login, border: InputBorder.none, filled: true),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 24.0),
          child: TextField(
            controller: nicknameController,
            autofocus: widget.login != null,
            maxLength: NicknameRepository.maxLength,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.nickname,
              helperText: l10n.nicknameHelp,
              helperMaxLines: 3,
              counterText: '',
              border: InputBorder.none,
              filled: true,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => Navigator.of(context).pop(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20.0),
                  child: Center(
                    child: Text(
                      l10n.cancel,
                      style: TextStyle(color: theme.colorScheme.onSurface, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32.0, child: Separator(axis: Axis.vertical)),
            Expanded(
              child: InkWell(
                onTap: _canSave ? _save : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20.0),
                  child: Center(
                    child: Text(
                      l10n.save,
                      style: TextStyle(
                        color: _canSave ? theme.colorScheme.primary : theme.disabledColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
