import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The sounds someone played last, newest first, by their content id. Kept
/// on this phone, with the rest of what belongs to one account (see
/// LocalData.personal): it is only there to make a sound quick to find
/// again, and losing it costs nothing else.
class RecentSounds extends ValueNotifier<List<String>> {
  RecentSounds._() : super(const []);

  static final instance = RecentSounds._();

  static const storageKey = 'sounds.recent';

  /// How many are remembered.
  static const max = 6;

  /// Reads what this phone holds for whoever is signed in now.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(storageKey) ?? const <String>[];
      if (!listEquals(stored, value)) value = stored;
    } catch (e) {
      debugPrint('Recent sounds unavailable: $e');
    }
  }

  /// [id] was just played: it moves to the front.
  Future<void> note(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // From storage, not from memory: another account may have signed in
      // since this was last read.
      final stored = prefs.getStringList(storageKey) ?? const <String>[];
      final next = [
        id,
        for (final other in stored)
          if (other != id) other,
      ].take(max).toList();
      value = next;
      await prefs.setStringList(storageKey, next);
    } catch (e) {
      debugPrint('Couldn\'t note a played sound: $e');
    }
  }

  @visibleForTesting
  void reset() => value = const [];
}
