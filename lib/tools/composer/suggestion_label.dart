/// The name on a chatter's pill in the compact suggestions, which have no room for a second line: the display name,
/// with the login after it when the display name isn't just the login in another case (a name in another script,
/// like `日本語 · nihongo`), since the login is what the completion types.
String chatterPillLabel({String? displayName, required String login}) {
  if (displayName == null || displayName.isEmpty) return login;
  if (displayName.toLowerCase() == login.toLowerCase()) return displayName;
  return '$displayName · $login';
}
