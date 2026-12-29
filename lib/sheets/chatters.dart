import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../components/modal.dart';
import '../components/tile.dart';
import '../data/repositories/nickname_repository.dart';
import '../l10n/app_localizations.dart';
import '../tmi/channel/channel.dart';
import '../tmi/client/client_lookups.dart';
import '../tmi/user.dart';
import 'components/modal_header.dart';
import 'user.dart';

class ChattersModal extends StatefulWidget {
  final Channel channel;

  const ChattersModal({
    super.key,
    required this.channel,
  });

  @override
  State<ChattersModal> createState() => _ChattersModalState();
}

class _ChattersModalState extends State<ChattersModal> {
  TextEditingController searchController = TextEditingController();
  late final List<User> chatters = widget.channel.recentChatters;
  Map<String, String> avatarUrls = {};

  @override
  void initState() {
    super.initState();
    unawaited(loadAvatars());
  }

  /// Profile pictures for the list in one batched Helix request per 100
  /// chatters. Without a login the list shows initials instead.
  Future<void> loadAvatars() async {
    // Initials are fine when the pictures can't be loaded.
    final urls = await widget.channel.client.profileImageUrls([for (final chatter in chatters) chatter.login!]);
    if (!mounted || urls.isEmpty) return;
    setState(() => avatarUrls = urls);
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: context.read<NicknameRepository>().changes,
    builder: (context, _) => _buildList(context),
  );

  Widget _buildList(BuildContext context) {
    final nicknames = context.read<NicknameRepository>();
    return ListView(
      children: [
        ModalHeader(title: AppLocalizations.of(context).chatters),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Material(
            borderRadius: BorderRadius.circular(128.0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: TextField(
                controller: searchController,
                decoration: InputDecoration(
                  border: InputBorder.none,
                  hintText: AppLocalizations.of(context).search,
                  isDense: true,
                ),
                onChanged: (text) => setState(() {}),
              ),
            ),
          ),
        ),
        for (final chatter in chatters.where((chatter) => nicknames.matches(chatter, searchController.text)))
          Tile(
            prefix: CircleAvatar(
              backgroundImage: avatarUrls[chatter.login] == null
                  ? null
                  : CachedNetworkImageProvider(avatarUrls[chatter.login]!),
              child: avatarUrls[chatter.login] == null
                  ? Text(nicknames.nameOf(chatter).characters.first.toUpperCase())
                  : null,
            ),
            title: nicknames.nameOf(chatter),
            subtitle: nicknames.nicknameOf(id: chatter.id, login: chatter.login) == null
                ? null
                : chatter.displayName ?? chatter.login,
            onTap: () {
              unawaited(
                Modal.show(
                  context: context,
                  child: UserModal(
                    login: chatter.login!,
                    userId: chatter.id,
                    channel: widget.channel,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
