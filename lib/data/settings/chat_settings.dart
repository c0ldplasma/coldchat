import 'package:hive_ce/hive_ce.dart';

import 'autocompletion_style.dart';

part 'chat_settings.g.dart';

@HiveType(typeId: 15)
class ChatSettings extends HiveObject {
  @HiveField(0)
  bool userAutocompletionWithAt = false;

  @HiveField(1)
  bool emoteAutocompletionWithColon = false;

  /// Whether image links in chat are shown as images right away. Off by default: the images live on arbitrary
  /// websites that neither Twitch nor anyone else moderates, so each one is only shown when the user asks.
  @HiveField(2, defaultValue: false)
  bool showLinkImages = false;

  /// [AutocompletionStyle.name] of how chatters, commands and emotes are suggested while typing. Saved as a name
  /// rather than an enum, so it needs no adapter of its own.
  @HiveField(3, defaultValue: 'compact')
  String autocompletionStyleName = AutocompletionStyle.compact.name;

  AutocompletionStyle get autocompletionStyle => AutocompletionStyle.fromName(autocompletionStyleName);

  set autocompletionStyle(AutocompletionStyle value) => autocompletionStyleName = value.name;
}
