/// How the composer suggests emotes for the word being typed (Settings → Emotes → Emote suggestions).
enum EmoteSuggestions {
  /// One row per emote, with its name and where it's from, like chatters and commands.
  list,

  /// One row of emote images without names, below a row of name pills for chatters and commands. The default.
  compact,

  /// No emote suggestions. Chatters and commands are still suggested.
  off;

  /// The value saved as [name], or the default [compact] for a missing or unknown one.
  static EmoteSuggestions fromName(String? name) =>
      EmoteSuggestions.values.firstWhere((value) => value.name == name, orElse: () => compact);

  /// Whether emotes matching the typed word are looked up at all.
  bool get suggestsEmotes => this != off;

  /// Whether the suggestions are rows scrolling sideways (name pills, emote images) instead of a list.
  bool get compactLayout => this == compact;
}
