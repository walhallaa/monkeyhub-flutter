import '../l10n/generated/app_localizations.dart';

/// Joins names for a whisper sentence, the way the design asks: up to
/// [maxNamed] are named in full ("Ayşe, Can and Deniz"), more read as names
/// and a count ("Ayşe, Can and 6 others"). Never "Everyone except…", which
/// cannot say which side a number counts.
///
/// [unknown] counts people whose names have not loaded yet. They are folded
/// into the count, never dropped: dropping them would turn "Whisper to you and
/// Can" into "Whisper to you", which says something false about who can read
/// it. With no names at all the sentence becomes a count ("2 people").
///
/// [maxNamed] is 3 for sentences with room (bubble headers, the picker's
/// summary) and 2 for one-line chrome like the composer lane, where three full
/// names truncate before saying who.
String whisperNames(
  AppLocalizations l10n,
  List<String> names, {
  int unknown = 0,
  int maxNamed = 3,
}) {
  final total = names.length + unknown;
  if (total == 0) return '';
  if (names.isEmpty) return l10n.whisperPeopleCount(total);
  if (unknown == 0 && names.length <= maxNamed) {
    switch (names.length) {
      case 1:
        return names[0];
      case 2:
        return l10n.whisperNamesTwo(names[0], names[1]);
      case 3:
        return l10n.whisperNamesThree(names[0], names[1], names[2]);
    }
  }
  // A count follows. Name two when two are known, else one.
  if (names.length >= 2 && maxNamed >= 2) {
    return l10n.whisperNamesMore(total - 2, names[0], names[1]);
  }
  return l10n.whisperNamesOneMore(total - 1, names[0]);
}
