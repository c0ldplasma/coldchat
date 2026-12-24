import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/notifications_cubit.dart';
import '../tmi/channel/channel_message.dart';
import '../tmi/channel/messages/channel_message_chat.dart';
import '../tools/list_geometry.dart';

/// Tells the [NotificationsCubit] which unread mentions are on screen in the chat list [child], so the bell doesn't
/// count what the user has already seen.
///
/// Only while the chat can really be seen: not with a sheet over it or the app in the background. While scrolling, it
/// waits until the chat rests, so mentions rushing past stay unread.
class MentionsSeenTracker extends StatefulWidget {
  /// What the list shows, in its order: newest first.
  final Iterable<ChannelMessage> messages;
  final ScrollController controller;

  /// The parts of the list covered by the controls floating over it.
  final EdgeInsets covered;
  final Widget child;

  const MentionsSeenTracker({
    super.key,
    required this.messages,
    required this.controller,
    required this.covered,
    required this.child,
  });

  @override
  State<MentionsSeenTracker> createState() => _MentionsSeenTrackerState();
}

class _MentionsSeenTrackerState extends State<MentionsSeenTracker> with WidgetsBindingObserver {
  static const Duration _rest = Duration(milliseconds: 250);

  /// Runs while the chat is scrolling, until it has been still for [_rest].
  Timer? _scrolling;
  bool _routeCurrent = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  // Also called when a sheet or dialog opens over the chat or closes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
    _checkAfterFrame();
  }

  @override
  void didUpdateWidget(MentionsSeenTracker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _checkAfterFrame();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAfterFrame();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrolling?.cancel();
    super.dispose();
  }

  void _checkAfterFrame() => WidgetsBinding.instance
    ..addPostFrameCallback((_) => _check())
    ..ensureVisualUpdate();

  bool _onScroll(ScrollNotification notification) {
    _scrolling?.cancel();
    _scrolling = Timer(_rest, _check);
    return false;
  }

  void _check() {
    if (!mounted || !_routeCurrent || (_scrolling?.isActive ?? false) || !widget.controller.hasClients) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    final notifications = context.read<NotificationsCubit>();
    // Runs for every new message, so it's over quickly in the usual case.
    if (notifications.state.unread == 0) return;
    final unread = {
      for (final mention in notifications.state.mentions)
        if (mention.unread) mention.message.id,
    };

    final position = widget.controller.position;
    final list = builtListItems(position);
    if (list == null) return;
    final messages = widget.messages.toList();
    final seen = <String>{};
    for (var child = list.firstChild; child != null; child = list.childAfter(child)) {
      final index = list.indexOf(child);
      final message = index < messages.length ? messages[index] : null;
      if (message is! ChannelMessageChat || !unread.contains(message.id)) continue;
      final onScreen = isItemOnScreen(
        start: list.constraints.precedingScrollExtent + (list.childScrollOffset(child) ?? 0.0) - position.pixels,
        extent: child.size.height,
        viewport: position.viewportDimension,
        coveredStart: widget.covered.bottom,
        coveredEnd: widget.covered.top,
      );
      if (onScreen) seen.add(message.id);
    }
    if (seen.isNotEmpty) notifications.markRead(seen);
  }

  @override
  Widget build(BuildContext context) => BlocListener<NotificationsCubit, NotificationsCubitState>(
    listener: (_, _) => _check(),
    child: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.child),
  );
}
