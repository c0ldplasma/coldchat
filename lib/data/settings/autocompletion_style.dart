/// How the composer suggests chatters, custom commands and emotes for the word being typed (Settings → Chat →
/// Autocomplete).
enum AutocompletionStyle {
  /// One row per suggestion, with a subtitle: a chatter's login, a command's text, an emote's source.
  list,

  /// Chatters and commands as a row of name pills, and emotes as a row of images below it, each scrolling sideways.
  /// The default.
  compact,

  /// No suggestions at all.
  off;

  /// The value saved as [name], or the default [compact] for a missing or unknown one.
  static AutocompletionStyle fromName(String? name) =>
      AutocompletionStyle.values.firstWhere((value) => value.name == name, orElse: () => compact);

  /// Whether anything is suggested.
  bool get isOn => this != off;

  /// Whether the suggestions are rows scrolling sideways (name pills, emote images) instead of a list.
  bool get compactLayout => this == compact;
}
