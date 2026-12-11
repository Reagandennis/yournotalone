import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/crisis_resources.dart';

/// Someone on the plan: a person to reach, or a professional.
@immutable
class PlanContact {
  const PlanContact({required this.name, required this.phone});

  factory PlanContact.fromJson(Map<String, dynamic> json) => PlanContact(
    name: (json['name'] as String? ?? '').trim(),
    phone: (json['phone'] as String? ?? '').trim(),
  );

  final String name;
  final String phone;

  bool get isEmpty => name.trim().isEmpty && phone.trim().isEmpty;

  /// Whether there's a number to call or text.
  bool get reachable => dialable(phone).replaceAll('+', '').length >= 3;

  /// WhatsApp needs the whole international number.
  bool get onWhatsApp =>
      phone.trim().startsWith('+') && dialable(phone).length >= 8;

  /// What to show: the name, else the number.
  String get label => name.trim().isNotEmpty ? name.trim() : phone.trim();

  Map<String, dynamic> toJson() => {'name': name.trim(), 'phone': phone.trim()};

  @override
  bool operator ==(Object other) =>
      other is PlanContact && other.name == name && other.phone == phone;

  @override
  int get hashCode => Object.hash(name, phone);
}

/// A personal safety plan, after the Stanley–Brown Safety Planning
/// Intervention: the steps someone works through, in order, when a crisis
/// is building — from noticing it to reaching a professional — and what
/// they're living for.
///
/// Everything is in the person's own words. It's kept only on the phone,
/// under their account (LocalData stashes `safety_plan.` keys per
/// account and deletes them with it).
@immutable
class SafetyPlan {
  const SafetyPlan({
    this.warningSigns = const [],
    this.coping = const [],
    this.distractions = const [],
    this.people = const [],
    this.professionals = const [],
    this.safeSpace = const [],
    this.reasons = const [],
    this.message = '',
    this.updatedAt,
  });

  factory SafetyPlan.fromJson(Map<String, dynamic> json) {
    List<String> texts(String key) => [
      for (final v in json[key] as List? ?? const [])
        if (v is String && v.trim().isNotEmpty) v.trim(),
    ];
    List<PlanContact> contacts(String key) => [
      for (final v in json[key] as List? ?? const [])
        if (v is Map) PlanContact.fromJson(Map<String, dynamic>.from(v)),
    ].where((c) => !c.isEmpty).toList();
    return SafetyPlan(
      warningSigns: texts('warning_signs'),
      coping: texts('coping'),
      distractions: texts('distractions'),
      people: contacts('people'),
      professionals: contacts('professionals'),
      safeSpace: texts('safe_space'),
      reasons: texts('reasons'),
      message: (json['message'] as String? ?? '').trim(),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
    );
  }

  final List<String> warningSigns;
  final List<String> coping;
  final List<String> distractions;
  final List<PlanContact> people;
  final List<PlanContact> professionals;
  final List<String> safeSpace;
  final List<String> reasons;

  /// The words put ready when texting someone on the plan; empty means the
  /// app's own.
  final String message;
  final DateTime? updatedAt;

  bool get isEmpty =>
      warningSigns.isEmpty &&
      coping.isEmpty &&
      distractions.isEmpty &&
      people.isEmpty &&
      professionals.isEmpty &&
      safeSpace.isEmpty &&
      reasons.isEmpty;

  /// The people who can be called or texted from the plan.
  List<PlanContact> get reachablePeople =>
      [for (final p in people) if (p.reachable) p];

  Map<String, dynamic> toJson() => {
    'warning_signs': warningSigns,
    'coping': coping,
    'distractions': distractions,
    'people': [for (final p in people) p.toJson()],
    'professionals': [for (final p in professionals) p.toJson()],
    'safe_space': safeSpace,
    'reasons': reasons,
    'message': message,
    if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
  };
}

/// A call to [phone].
Uri callUri(String phone) => Uri(scheme: 'tel', path: dialable(phone));

/// A text to [phone] with [body] ready to send. Spaces as %20, not "+",
/// which the Messages app would show as it is.
Uri smsUri(String phone, String body) =>
    Uri.parse('sms:${dialable(phone)}?body=${Uri.encodeComponent(body)}');

/// A WhatsApp chat with [phone] (international format) and [body] ready.
Uri whatsAppUri(String phone, String body) => Uri.parse(
  'https://wa.me/${dialable(phone).replaceAll('+', '')}'
  '?text=${Uri.encodeComponent(body)}',
);

/// Where the plan is kept: on the phone, for whoever is signed in.
class SafetyPlanStore extends ChangeNotifier {
  SafetyPlanStore._();

  static final instance = SafetyPlanStore._();

  /// Under `safety_plan.`, one of LocalData's personal prefixes.
  static const key = 'safety_plan.v1';

  /// Read fresh each time: LocalData swaps in another person's keys when
  /// someone else signs in.
  Future<SafetyPlan> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null) return const SafetyPlan();
      return SafetyPlan.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (e) {
      debugPrint('Safety plan unreadable: $e');
      return const SafetyPlan();
    }
  }

  /// Saves [plan], stamped with [now]. Returns the plan as saved.
  Future<SafetyPlan> save(SafetyPlan plan, {DateTime? now}) async {
    final stamped = SafetyPlan(
      warningSigns: plan.warningSigns,
      coping: plan.coping,
      distractions: plan.distractions,
      people: plan.people,
      professionals: plan.professionals,
      safeSpace: plan.safeSpace,
      reasons: plan.reasons,
      message: plan.message,
      updatedAt: now ?? DateTime.now(),
    );
    final prefs = await SharedPreferences.getInstance();
    if (stamped.isEmpty) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, jsonEncode(stamped.toJson()));
    }
    notifyListeners();
    return stamped;
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
    notifyListeners();
  }
}
