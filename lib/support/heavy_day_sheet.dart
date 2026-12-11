import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../brand.dart';
import '../home/mood_face.dart';
import '../l10n/l10n.dart';
import '../home/mood_scale.dart';
import '../safety_plan/safety_plan.dart';
import '../safety_plan/safety_plan_screen.dart';
import '../therapy/therapy_screen.dart';
import 'crisis_resources.dart';
import 'crisis_screen.dart';

/// Shown after an "Awful" check-in.
///
/// A heavy day is a reason to talk to someone, and usually not an
/// emergency, so this leads with the therapist. The emergency numbers
/// stay one tap away at the bottom for the times it is more than that,
/// and the full crisis page is a link from there.
Future<void> showHeavyDaySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _HeavyDaySheet(
      onBook: () {
        Navigator.of(sheetContext).pop();
        Navigator.of(context).push(TherapyScreen.route());
      },
      onMoreHelp: () {
        Navigator.of(sheetContext).pop();
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CrisisScreen()),
        );
      },
      onSafetyPlan: () {
        Navigator.of(sheetContext).pop();
        Navigator.of(context).push(SafetyPlanScreen.route());
      },
    ),
  );
}

class _HeavyDaySheet extends StatelessWidget {
  const _HeavyDaySheet({
    required this.onBook,
    required this.onMoreHelp,
    required this.onSafetyPlan,
  });

  final VoidCallback onBook;
  final VoidCallback onMoreHelp;

  /// Only offered once there's a plan: this is no moment to make one.
  final VoidCallback onSafetyPlan;

  Future<void> _call(BuildContext context, String number) async {
    final uri = Uri(scheme: 'tel', path: dialable(number));
    try {
      final launched =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) throw Exception('not launched');
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.heavyDayCouldNotCall(number))),
      );
    }
  }

  Widget _callButton(
    BuildContext context, {
    required String name,
    required String number,
  }) {
    final c = context.brand;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => _call(context, number),
          icon: Icon(Icons.call_rounded, size: 18, color: c.red),
          label: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextSpan(
                  text: '  ·  $number',
                  style: TextStyle(color: c.textMuted),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: c.ink,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            side: BorderSide(color: c.border, width: 1.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }

  // Rebuilt when where the phone is is found out after the sheet opened (or
  // a country is chosen), so the numbers follow.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CrisisCountrySetting.instance,
    builder: (context, _) => _buildSheet(context),
  );

  Widget _buildSheet(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final region = defaultCrisisRegion();
    final lines = [
      for (final line in region.lines)
        if (line.phone != null) line,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(child: MoodFace(level: moodLevels.first, size: 56)),
            const SizedBox(height: 16),
            Text(
              l10n.heavyDayTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: c.ink,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.heavyDayBody,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: c.textMuted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onBook,
              child: Text(l10n.crisisBookSession),
            ),
            const SizedBox(height: 2),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.commonNotNow),
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: c.border),
            const SizedBox(height: 16),
            Text(
              l10n.heavyDayRightNow,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
            const SizedBox(height: 10),
            _callButton(
              context,
              name: l10n.heavyDayEmergency,
              number: region.emergency,
            ),
            for (final line in lines)
              _callButton(context, name: line.name, number: line.phone!),
            // Which country these are for: a wrong guess (a phone abroad, a
            // borrowed SIM) has to be visible to be put right, on the page
            // the button below opens.
            if (region.code != internationalRegion.code)
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 2),
                child: Text(
                  l10n.heavyDayNumbersFor(region.label),
                  style: TextStyle(fontSize: 12, color: c.textMuted),
                ),
              ),
            FutureBuilder<SafetyPlan>(
              future: SafetyPlanStore.instance.load(),
              builder: (context, snapshot) {
                if (snapshot.data?.isEmpty ?? true) {
                  return const SizedBox.shrink();
                }
                return Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: onSafetyPlan,
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    icon: const Icon(Icons.shield_outlined, size: 18),
                    label: Text(l10n.safetyPlanOpen),
                  ),
                );
              },
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onMoreHelp,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  foregroundColor: c.red,
                ),
                child: Text(l10n.heavyDayMoreHelp),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
