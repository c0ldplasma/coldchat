/// How the composer suggests emotes for the word being typed (Settings → Emotes → Emote suggestions).
enum EmoteSuggestions {
  /// One row per emote, with its name and where it's from, like chatters and commands.
  list,

  /// One row of emote images without names, below the chatter and command rows.
  compact,

  /// No emote suggestions. Chatters and commands are still suggested.
  off;

  /// The value saved as [name], or [list] for a missing or unknown one (installs from before the setting).
  static EmoteSuggestions fromName(String? name) =>
      EmoteSuggestions.values.firstWhere((value) => value.name == name, orElse: () => list);

  /// Whether emotes matching the typed word are looked up at all.
  bool get suggestsEmotes => this != off;

  /// Whether the matching emotes are shown in their own row of images instead of as list rows.
  bool get showsEmoteRow => this == compact;
}
