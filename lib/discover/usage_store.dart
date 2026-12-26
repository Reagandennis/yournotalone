import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'content_index.dart';
import 'recs_cohort.dart';

/// One timed practice opened, and whether it was seen through.
class _Start {
  _Start(this.id, this.at, {this.finished = false, this.reported = false});

  final String id;
  final DateTime at;
  bool finished;

  /// Counted as abandoned in the metrics already.
  bool reported;

  Map<String, dynamic> toJson() => {
    'id': id,
    's': at.toIso8601String(),
    if (finished) 'f': true,
    if (reported) 'r': true,
  };

  static _Start? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String || json['s'] is! String) {
      return null;
    }
    final at = DateTime.tryParse(json['s'] as String);
    if (at == null) return null;
    return _Start(
      json['id'] as String,
      at,
      finished: json['f'] == true,
      reported: json['r'] == true,
    );
  }
}

/// What this person reaches for, kept on this device: how often each kind
/// of content is opened (so Home can put their favourites first) and their
/// recent searches. Nothing here leaves the phone, and losing it costs
/// nothing but the ordering.
class UsageStore {
  UsageStore._();

  static final instance = UsageStore._();

  static const _opensKey = 'discover.opens';
  static const _searchesKey = 'discover.recent_searches';
  static const _maxSearches = 6;
  static const _startsKey = 'discover.starts';
  static const _maxStarts = 60;

  /// The kinds with a clear end (the session completes and is logged), so
  /// not finishing one means something. A tool or a lesson has no such
  /// moment, and a sound loops for as long as you like.
  static const timedKinds = {ContentKind.meditation, ContentKind.breathing};

  /// Opened and not finished this long after: abandoned.
  static const abandonedAfter = Duration(hours: 2);

  /// How far back abandoned sessions still count against an item.
  static const abandonedWindow = Duration(days: 14);

  Future<void> recordOpen(ContentKind kind) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final counts = _decode(prefs.getString(_opensKey));
      counts[kind.name] = (counts[kind.name] ?? 0) + 1;
      await prefs.setString(_opensKey, jsonEncode(counts));
    } catch (e) {
      debugPrint('Couldn\'t record a visit: $e');
    }
  }

  /// Opens per kind, by [ContentKind.name].
  Future<Map<String, int>> openCounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return _decode(prefs.getString(_opensKey));
    } catch (e) {
      debugPrint('Visit counts unavailable: $e');
      return {};
    }
  }

  Map<String, int> _decode(String? raw) {
    if (raw == null) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries)
          e.key: (e.value as num).toInt(),
      };
    } catch (_) {
      return {};
    }
  }

  Future<List<_Start>> _starts(SharedPreferences prefs) async {
    try {
      final raw = prefs.getString(_startsKey);
      if (raw == null) return [];
      return [
        for (final x in jsonDecode(raw) as List) ?_Start.fromJson(x),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveStarts(SharedPreferences prefs, List<_Start> starts) =>
      prefs.setString(
        _startsKey,
        jsonEncode([
          for (final s in starts.take(_maxStarts)) s.toJson(),
        ]),
      );

  /// A timed practice ([timedKinds]) was opened.
  Future<void> noteStarted(ContentItem item, {DateTime? now}) async {
    if (!timedKinds.contains(item.kind)) return;
    countOutcome('practice.started', {'kind': item.kind.name});
    try {
      final prefs = await SharedPreferences.getInstance();
      final starts = await _starts(prefs);
      await _saveStarts(prefs, [_Start(item.id, now ?? DateTime.now()), ...starts]);
    } catch (e) {
      debugPrint('Couldn\'t note a start: $e');
    }
  }

  /// The timed practices opened last, newest first, each once.
  Future<List<String>> recentTimed({int max = 6}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = <String>{};
      return [
        for (final start in await _starts(prefs))
          if (seen.add(start.id)) start.id,
      ].take(max).toList();
    } catch (e) {
      debugPrint('Recent sessions unavailable: $e');
      return const [];
    }
  }

  /// A practice was finished and logged: [kind] and [title] as
  /// [PracticeRepository.logSession] has them. Marks its latest open
  /// start. Urge surfing is logged as a meditation but listed under
  /// recovery, so both ids are tried.
  Future<void> noteFinished(String kind, String title, {DateTime? now}) async {
    countOutcome('practice.finished', {'kind': kind});
    try {
      final prefs = await SharedPreferences.getInstance();
      final starts = await _starts(prefs);
      final ids = {'$kind:$title', 'recovery:$title'};
      final open = starts.where((s) => ids.contains(s.id) && !s.finished);
      if (open.isEmpty) return;
      open.first.finished = true;
      await _saveStarts(prefs, starts);
    } catch (e) {
      debugPrint('Couldn\'t note a finish: $e');
    }
  }

  /// Timed practices started and not finished in the last two weeks, by
  /// item id: how many times each. Ones newly found are counted in the
  /// metrics once.
  Future<Map<String, int>> abandoned({DateTime? now}) async {
    final at = now ?? DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      final starts = await _starts(prefs);
      final out = <String, int>{};
      var changed = false;
      for (final s in starts) {
        final age = at.difference(s.at);
        if (s.finished || age < abandonedAfter || age > abandonedWindow) {
          continue;
        }
        out[s.id] = (out[s.id] ?? 0) + 1;
        if (!s.reported) {
          s.reported = true;
          changed = true;
          countOutcome('practice.abandoned', {'kind': s.id.split(':').first});
        }
      }
      if (changed) await _saveStarts(prefs, starts);
      return out;
    } catch (e) {
      debugPrint('Abandoned sessions unavailable: $e');
      return {};
    }
  }

  /// Newest first.
  Future<List<String>> recentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_searchesKey) ?? const [];
    } catch (e) {
      debugPrint('Recent searches unavailable: $e');
      return const [];
    }
  }

  Future<void> recordSearch(String query) async {
    final q = query.trim();
    if (q.length < 2) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = [
        q,
        for (final s in prefs.getStringList(_searchesKey) ?? const <String>[])
          if (s.toLowerCase() != q.toLowerCase()) s,
      ].take(_maxSearches).toList();
      await prefs.setStringList(_searchesKey, list);
    } catch (e) {
      debugPrint('Couldn\'t save a search: $e');
    }
  }

  Future<void> clearSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_searchesKey);
    } catch (e) {
      debugPrint('Couldn\'t clear searches: $e');
    }
  }
}
