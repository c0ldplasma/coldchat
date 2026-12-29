import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../components/edge_fade.dart';
import '../components/flash.dart';
import '../components/glass.dart';
import '../components/pressable.dart';
import '../components/size_reporter.dart';
import '../data/repositories/nickname_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../l10n/app_localizations.dart';
import '../tmi/channel/channel.dart';
import '../tmi/channel/channel_message.dart';
import '../tmi/channel/channel_messages.dart';
import '../tmi/channel/message_jump.dart';
import '../tmi/channel/messages/channel_message_chat.dart';
import '../tools/chat_search.dart';
import '../tools/list_geometry.dart';
import '../tools/list_jump.dart';
import 'avatar_button.dart';
import 'chat_avatar_visibility.dart';
import 'chat_message.dart';
import 'mentions_seen_tracker.dart';

/// The chat list's top padding. Scrolled all the way up, the oldest message has to sit below the floating search bar
/// and avatar, which take [overlayHeight] from the top of the chat (safe area included), instead of behind them.
/// [insetTop] is the top of the padding the chat was given; until the overlay is measured the list keeps 8 px below it.
double chatListTopPadding({required double insetTop, required double overlayHeight}) =>
    max(insetTop + 8.0, overlayHeight);

class ChatView extends StatefulWidget {
  final Channel channel;
  final bool Function(ChannelMessage message)? filter;
  final EdgeInsets? padding;

  const ChatView({
    super.key,
    required this.channel,
    this.filter,
    this.padding,
  });

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  TextEditingController searchController = TextEditingController();
  final FocusNode searchFocusNode = FocusNode();
  ScrollController scrollController = ScrollController();
  List<ChannelMessage>? scrollMessages;

  /// The [ChatMessage] built for each message. Giving the list the same widget again lets Flutter skip rebuilding a
  /// message that didn't change when another one arrives. Messages rebuilt in place ([ChannelMessages.revision]) and a
  /// changed message appearance need new widgets, so then all of them are dropped.
  Expando<ChatMessage> _messageWidgets = Expando();
  int _messageWidgetsRevision = 0;
  late final Listenable _messageAppearanceChanges;

  void _dropMessageWidgets() => _messageWidgets = Expando();

  ChatMessage _messageWidget(ChannelMessage message) => _messageWidgets[message] ??= ChatMessage(
    key: ObjectKey(message),
    message: message,
    flash: identical(message, _flashing),
  );

  /// The message a jump just went to, while it flashes.
  ChannelMessage? _flashing;
  Timer? _flashTimer;

  void _setFlashing(ChannelMessage? message) {
    _flashTimer?.cancel();
    if (identical(message, _flashing)) return;
    setState(() {
      // Only these two need a new widget.
      for (final changed in [?_flashing, ?message]) {
        _messageWidgets[changed] = null;
      }
      _flashing = message;
    });
    // Over, so it doesn't flash again when it's scrolled out of view and back.
    if (message != null) _flashTimer = Timer(Flash.duration, () => _setFlashing(null));
  }

  /// Shows the message asked for in [Channel.messageJump], if any: scrolls to it and lets it flash.
  Future<void> _jumpToRequested() async {
    final jump = widget.channel.messageJump;
    final message = jump.state;
    // The user card shows a filtered copy of the chat; jumps are for the channel's own view.
    if (message == null || widget.filter != null) return;
    _setFlashing(null);
    searchFocusNode.unfocus();
    setState(() {
      // The message may be hidden by the search, or newer than the snapshot the chat is paused at.
      searchController.clear();
      scrollMessages = widget.channel.channelMessages.state;
    });
    final found = await _scrollTo(message, isCurrent: () => mounted && identical(jump.state, message));
    // Off screen before it got there: the next view of the channel does it. Or replaced by a newer jump.
    if (!mounted || !identical(jump.state, message)) return;
    jump.done(message);
    // At the bottom the chat goes on live, like after scrolling there by hand.
    if (scrollController.position.pixels <= scrollController.position.minScrollExtent) {
      setState(() => scrollMessages = null);
    }
    if (found) _setFlashing(message);
  }

  /// Scrolls [message] to the middle of the chat. The list only knows where the messages it has built are, so this
  /// goes to where the message should be, looks at what got built there, and repeats that until it's the message.
  Future<bool> _scrollTo(ChannelMessage message, {required bool Function() isCurrent}) async {
    for (var step = 0; step < 50; step++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!isCurrent()) return false;
      final messages = scrollMessages ?? widget.channel.channelMessages.state;
      final position = messages.indexWhere((m) => identical(m, message));
      final list = builtListItems(scrollController.position);
      final first = list?.firstChild;
      final last = list?.lastChild;
      if (position < 0 || list == null || first == null || last == null) return false;
      // The list is reversed: the newest message is at index 0.
      final target = messages.length - 1 - position;
      for (RenderBox? child = first; child != null; child = list.childAfter(child)) {
        if (list.indexOf(child) != target) continue;
        await scrollController.position.ensureVisible(child, alignment: 0.5);
        return true;
      }
      final offset =
          list.constraints.precedingScrollExtent +
          estimatedItemOffset(
            target: target,
            firstIndex: list.indexOf(first),
            firstOffset: list.childScrollOffset(first)!,
            lastIndex: list.indexOf(last),
            lastEnd: list.childScrollOffset(last)! + last.size.height,
          ) -
          scrollController.position.viewportDimension / 2;
      scrollController.jumpTo(
        offset.clamp(scrollController.position.minScrollExtent, scrollController.position.maxScrollExtent),
      );
    }
    return false;
  }

  /// Height of the search bar row (and avatar) floating over the top of the list, measured after layout. It's laid out
  /// even while faded out, so it stays the same whether the controls are shown or not.
  double _overlayHeight = 0.0;

  void _onOverlaySize(Size size) {
    if (!mounted || size.height == _overlayHeight) return;
    setState(() => _overlayHeight = size.height);
  }

  // Keep the top chrome (search bar, notifications bell, scroll-to-bottom
  // button) visible for a while after the user stops interacting instead of
  // hiding it the instant they reach the bottom.
  bool _chromeVisible = false;
  Timer? _hideChromeTimer;
  static const Duration _chromeLinger = Duration(seconds: 3);
  static const Duration _chromeStartupLinger = Duration(seconds: 6);

  void _showChrome({Duration linger = _chromeLinger}) {
    _hideChromeTimer?.cancel();
    if (!_chromeVisible) {
      _chromeVisible = true;
      if (mounted) setState(() {});
    }
    _hideChromeTimer = Timer(linger, () {
      if (!mounted) return;
      setState(() => _chromeVisible = false);
    });
  }

  @override
  void initState() {
    super.initState();
    unawaited(widget.channel.client.history.ensureRecentMessages(widget.channel));
    // Show the chrome a bit longer right after the view appears.
    WidgetsBinding.instance.addPostFrameCallback((_) => _showChrome(linger: _chromeStartupLinger));
    // Asked for before this view was built, e.g. when its tab is opened for it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_jumpToRequested());
    });
    searchFocusNode.addListener(() => setState(() {}));
    _messageAppearanceChanges = context.read<SettingsRepository>().messageAppearanceChanges
      ..addListener(_dropMessageWidgets);
  }

  @override
  void didUpdateWidget(ChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // [ChannelMessages.revision] counts per channel.
    if (oldWidget.channel != widget.channel) _dropMessageWidgets();
  }

  @override
  void dispose() {
    _hideChromeTimer?.cancel();
    _flashTimer?.cancel();
    _messageAppearanceChanges.removeListener(_dropMessageWidgets);
    searchController.dispose();
    searchFocusNode.dispose();
    scrollController.dispose();
    super.dispose();
  }

  /// The user card's filtered copy of the chat doesn't count as having seen a mention.
  Widget _trackMentions(Iterable<ChannelMessage> messages, Widget list) => widget.filter != null
      ? list
      : MentionsSeenTracker(
          messages: messages,
          controller: scrollController,
          covered: widget.padding ?? EdgeInsets.zero,
          child: list,
        );

  @override
  Widget build(BuildContext context) => BlocListener<MessageJump, ChannelMessage?>(
    bloc: widget.channel.messageJump,
    listener: (context, _) => unawaited(_jumpToRequested()),
    child: _buildChat(context),
  );

  Widget _buildChat(BuildContext context) => ListenableBuilder(
    listenable: context.read<SettingsRepository>().messageAppearanceChanges,
    builder: (context, _) => BlocBuilder<ChannelMessages, List<ChannelMessage>>(
      bloc: widget.channel.channelMessages,
      buildWhen: (state1, state2) => scrollMessages == null,
      builder: (context, _) {
        // Not the builder's state, which stays at the last one before the chat was paused (buildWhen): back at the
        // bottom, the messages that came in since have to show up right away.
        final live = widget.channel.channelMessages.state;
        final searching = searchController.text.isNotEmpty;
        // Never fade out the search bar while it's in use, or the user can't
        // tell why the chat is filtered.
        final chromeShown = scrollMessages != null || _chromeVisible || searching || searchFocusNode.hasFocus;
        var messages = (scrollMessages ?? live).reversed;
        // Filter both the live list and the paused snapshot. Filtering only
        // the snapshot made the search depend on the scroll position.
        if (searching) {
          final nicknames = context.read<NicknameRepository>();
          messages = messages
              .where(
                (element) =>
                    element is ChannelMessageChat &&
                    chatSearchMatches(
                      searchController.text,
                      names: [element.user.displayName ?? element.user.login ?? '', nicknames.nameOf(element.user)],
                      body: element.body,
                    ),
              )
              .toList();
        }
        if (widget.filter != null) messages = messages.where((element) => widget.filter!(element)).toList();
        final revision = widget.channel.channelMessages.revision;
        if (revision != _messageWidgetsRevision) {
          _messageWidgetsRevision = revision;
          _dropMessageWidgets();
        }
        // Where each message is now, built on the first lookup of this build. A new message goes in at index 0 (the
        // list is reversed) and moves every other one up by one; this lets the list find a message's new index and
        // keep its element, instead of giving its old element to whatever message is at its old index now.
        Map<ChannelMessage, int>? indices;
        return Stack(
          children: [
            Positioned.fill(
              child: NotificationListener<ScrollNotification>(
                onNotification: (scrollNotification) {
                  if (scrollNotification is ScrollUpdateNotification || scrollNotification is ScrollStartNotification) {
                    _showChrome();
                  }
                  if (scrollNotification is ScrollUpdateNotification &&
                      scrollMessages == null &&
                      scrollController.position.pixels > scrollController.position.minScrollExtent) {
                    scrollMessages = live;
                    setState(() {});
                  }
                  if (scrollNotification is ScrollEndNotification &&
                      scrollMessages != null &&
                      scrollController.position.pixels <= scrollController.position.minScrollExtent) {
                    scrollMessages = null;
                    setState(() {});
                  }
                  return true;
                },
                child: _trackMentions(
                  messages,
                  ListView.builder(
                    // padding: MediaQuery.of(context).padding.copyWith(bottom: MediaQuery.of(context).padding.bottom + 8.0),
                    padding: (widget.padding ?? EdgeInsets.zero).copyWith(
                      top: chatListTopPadding(insetTop: widget.padding?.top ?? 0, overlayHeight: _overlayHeight),
                      bottom: (widget.padding?.bottom ?? 0) + 8.0,
                    ),
                    reverse: true,
                    // A chat too short to scroll would otherwise ignore drags, and the scroll notifications above are
                    // the only way to bring back the hidden search bar, bell and avatar.
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: messages.length,
                    controller: scrollController,
                    itemBuilder: (BuildContext context, int index) => _messageWidget(messages.elementAt(index)),
                    findChildIndexCallback: (key) {
                      if (key is! ObjectKey) return null;
                      indices ??= Map.identity()
                        ..addEntries(messages.indexed.map((entry) => MapEntry(entry.$2, entry.$1)));
                      return indices![key.value];
                    },
                  ),
                ),
              ),
            ),
            // Behind the status bar and the search and avatar pills, which the messages scroll under.
            if ((widget.padding?.top ?? 0.0) > 0.0)
              Positioned(
                left: 0.0,
                right: 0.0,
                top: 0.0,
                child: EdgeFade.top(height: (widget.padding?.top ?? 0.0) + 72.0),
              ),
            SizeReporter(
              onSize: _onOverlaySize,
              child: SafeArea(
                // The bottom inset is below the composer, not under this row; it would only inflate the measured height.
                bottom: false,
                child: Row(
                  children: [
                    Expanded(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: chromeShown ? 1.0 : 0.0,
                        child: IgnorePointer(
                          ignoring: !chromeShown,
                          child: Padding(
                            // 12 points from the edge, like the composer and the channel switcher.
                            padding: const EdgeInsets.fromLTRB(12.0, 8.0, 8.0, 8.0),
                            // Glass, like the composer and the channel switcher floating over the bottom.
                            child: Glass(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                child: TextField(
                                  controller: searchController,
                                  focusNode: searchFocusNode,
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    hintText: AppLocalizations.of(context).search,
                                    isDense: true,
                                    // Like the home tab's search field: accent icon on the neutral pill.
                                    prefixIcon: Padding(
                                      padding: const EdgeInsetsDirectional.only(end: 8.0),
                                      child: Icon(
                                        Icons.search,
                                        size: 20.0,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                    ),
                                    prefixIconConstraints: const BoxConstraints(),
                                    suffixIconConstraints: const BoxConstraints(),
                                    suffixIcon: searching
                                        ? GestureDetector(
                                            onTap: () => setState(() => searchController.clear()),
                                            child: const Icon(Icons.close_rounded, size: 20.0),
                                          )
                                        : null,
                                  ),
                                  onChanged: (text) => setState(() {}),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.filter == null)
                      ChatAvatarVisibility(
                        chromeShown: chromeShown,
                        child: const Padding(
                          padding: EdgeInsets.only(top: 8.0, right: 12.0, bottom: 8.0),
                          child: AvatarButton(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              // Above the composer and the channel switcher floating over the chat.
              bottom: (widget.padding?.bottom ?? 0.0) + 12.0,
              // Lined up with the channel switcher's search button below, 12 points from the edge.
              right: 12.0,
              child: SafeArea(
                bottom: false,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: scrollMessages != null ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: scrollMessages == null,
                    // A round glass button like the composer's, over the messages it scrolls.
                    child: Pressable(
                      onTap: () {
                        scrollMessages = null;
                        setState(() {});
                        WidgetsBinding.instance.scheduleFrameCallback((_) {
                          scrollController.jumpTo(scrollController.position.minScrollExtent);
                        });
                        searchController.text = '';
                      },
                      child: Glass(
                        shape: const CircleBorder(),
                        child: SizedBox.square(
                          dimension: 44.0,
                          child: Icon(Icons.keyboard_arrow_down_rounded, color: Theme.of(context).colorScheme.primary),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
