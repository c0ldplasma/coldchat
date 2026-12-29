/// Whether the chat's search shows a message of [body] whose author goes by any of [names] (Twitch name, nickname).
/// Matches `name: body` ignoring case, so a search can be a name, a part of the text, or `name:` for one user's
/// messages.
bool chatSearchMatches(String search, {required Iterable<String> names, required String body}) {
  final lower = search.toLowerCase();
  return names.any((name) => '$name: $body'.toLowerCase().contains(lower));
}
