import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth/auth_ui.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../l10n/l10n.dart';
import '../support/crisis_resources.dart';
import '../therapy/session_format.dart';
import '../therapy/therapy_screen.dart';
import 'safety_plan.dart';
import 'safety_plan_editor.dart';

/// The steps of a plan, in the order they're worked through.
enum PlanStep {
  warningSigns,
  coping,
  distractions,
  people,
  professionals,
  safeSpace,
  reasons;

  String title(AppLocalizations l10n) => switch (this) {
    warningSigns => l10n.safetyPlanWarningTitle,
    coping => l10n.safetyPlanCopingTitle,
    distractions => l10n.safetyPlanDistractTitle,
    people => l10n.safetyPlanPeopleTitle,
    professionals => l10n.safetyPlanProsTitle,
    safeSpace => l10n.safetyPlanSafeTitle,
    reasons => l10n.safetyPlanReasonsTitle,
  };

  String hint(AppLocalizations l10n) => switch (this) {
    warningSigns => l10n.safetyPlanWarningHint,
    coping => l10n.safetyPlanCopingHint,
    distractions => l10n.safetyPlanDistractHint,
    people => l10n.safetyPlanPeopleHint,
    professionals => l10n.safetyPlanProsHint,
    safeSpace => l10n.safetyPlanSafeHint,
    reasons => l10n.safetyPlanReasonsHint,
  };

  /// Ideas to start from, tapped to add. None for the steps that are
  /// people: those have to be their own.
  List<String> ideas(AppLocalizations l10n) {
    final joined = switch (this) {
      warningSigns => l10n.safetyPlanWarningIdeas,
      coping => l10n.safetyPlanCopingIdeas,
      distractions => l10n.safetyPlanDistractIdeas,
      safeSpace => l10n.safetyPlanSafeIdeas,
      reasons => l10n.safetyPlanReasonsIdeas,
      people || professionals => '',
    };
    return [
      for (final idea in joined.split('|'))
        if (idea.trim().isNotEmpty) idea.trim(),
    ];
  }

  IconData get icon => switch (this) {
    warningSigns => Icons.visibility_outlined,
    coping => Icons.self_improvement_rounded,
    distractions => Icons.groups_outlined,
    people => Icons.favorite_outline_rounded,
    professionals => Icons.local_hospital_outlined,
    safeSpace => Icons.home_outlined,
    reasons => Icons.wb_sunny_outlined,
  };

  Color get color => switch (this) {
    warningSigns || safeSpace => Pillars.yellow,
    coping || distractions => Pillars.blue,
    people || professionals => Pillars.red,
    reasons => Pillars.yellow,
  };
}

/// Opens [uri] in the phone's app for it; says so when it can't.
Future<void> openPlanLink(BuildContext context, Uri uri) async {
  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) throw Exception('not launched');
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.l10n.crisisCouldNotOpen(
            uri.scheme == 'tel' ? uri.path : '$uri',
          ),
        ),
      ),
    );
  }
}

/// The words put ready when texting someone from the plan.
String planMessage(AppLocalizations l10n, SafetyPlan plan) =>
    plan.message.isNotEmpty ? plan.message : l10n.safetyPlanDefaultMessage;

/// Call, text or WhatsApp the people on the plan, from a sheet.
Future<void> showReachPeopleSheet(BuildContext context, SafetyPlan plan) {
  final l10n = context.l10n;
  final message = planMessage(l10n, plan);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      final c = sheetContext.brand;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.85,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
            children: [
              Text(
                l10n.safetyPlanReachSheetTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.safetyPlanReachSheetBody(message),
                style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.45),
              ),
              const SizedBox(height: 16),
              for (final person in plan.reachablePeople)
                ContactActions(contact: person, message: message),
            ],
          ),
        ),
      );
    },
  );
}

/// A person on the plan with buttons to call, text, or (with an
/// international number) WhatsApp them.
class ContactActions extends StatelessWidget {
  const ContactActions({
    super.key,
    required this.contact,
    required this.message,
    this.textToo = true,
  });

  final PlanContact contact;
  final String message;

  /// False for professionals: a clinic's line is for calling.
  final bool textToo;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    Widget action(IconData icon, String label, Uri uri) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: OutlinedButton.icon(
          onPressed: () => openPlanLink(context, uri),
          icon: Icon(icon, size: 17),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          style: OutlinedButton.styleFrom(
            foregroundColor: c.ink,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            side: BorderSide(color: c.border, width: 1.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            contact.label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          if (contact.name.isNotEmpty && contact.phone.isNotEmpty)
            Text(
              contact.phone,
              style: TextStyle(fontSize: 12.5, color: c.textMuted),
            ),
          if (contact.reachable) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                action(
                  Icons.call_rounded,
                  l10n.safetyPlanCall,
                  callUri(contact.phone),
                ),
                if (textToo)
                  action(
                    Icons.sms_rounded,
                    l10n.safetyPlanText,
                    smsUri(contact.phone, message),
                  ),
                if (textToo && contact.onWhatsApp)
                  action(
                    Icons.chat_rounded,
                    l10n.safetyPlanWhatsApp,
                    whatsAppUri(contact.phone, message),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// My safety plan: the steps, in order, for when things get very hard —
/// or, before there is one, what it is and a way to make it.
///
/// Never behind the journal lock: it's for the worst moments, when a
/// locked door would be one more thing between someone and help.
class SafetyPlanScreen extends StatefulWidget {
  const SafetyPlanScreen({super.key, this.store});

  /// For tests; the app's own otherwise.
  final SafetyPlanStore? store;

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SafetyPlanScreen());

  @override
  State<SafetyPlanScreen> createState() => _SafetyPlanScreenState();
}

class _SafetyPlanScreenState extends State<SafetyPlanScreen> {
  SafetyPlanStore get _store => widget.store ?? SafetyPlanStore.instance;
  SafetyPlan? _plan;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final plan = await _store.load();
    if (mounted) setState(() => _plan = plan);
  }

  Future<void> _edit() async {
    final saved = await Navigator.of(context).push<SafetyPlan>(
      SafetyPlanEditor.route(_plan ?? const SafetyPlan(), store: _store),
    );
    if (saved != null && mounted) setState(() => _plan = saved);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final plan = _plan;
    return Scaffold(
      body: SafeArea(
        child: ReadableWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(28, 12, 28, 32),
            children: [
              const Align(alignment: Alignment.centerLeft, child: BackChip()),
              const SizedBox(height: 20),
              Text(
                l10n.safetyPlanTitle,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              const PillarStripe(),
              const SizedBox(height: 16),
              if (plan == null)
                const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (plan.isEmpty)
                ..._intro(context)
              else
                ..._steps(context, plan),
              const SizedBox(height: 26),
              _emergency(context),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _intro(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    return [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: c.tint(Pillars.blue, 0.07),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.shield_outlined, size: 30, color: c.accent(Pillars.blue)),
            const SizedBox(height: 12),
            Text(
              l10n.safetyPlanIntroTitle,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: c.ink,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.safetyPlanIntroBody,
              style: TextStyle(fontSize: 14, color: c.ink, height: 1.55),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.safetyPlanIntroTime,
              style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.5),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      for (final (i, step) in PlanStep.values.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              _stepNumber(context, i + 1, step.color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  step.title(l10n),
                  style: TextStyle(fontSize: 14, color: c.ink),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 18),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton(onPressed: _edit, child: Text(l10n.safetyPlanMake)),
      ),
      const SizedBox(height: 10),
      Text(
        l10n.safetyPlanPrivate,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12.5, color: c.textMuted),
      ),
    ];
  }

  Widget _stepNumber(BuildContext context, int number, Color color) {
    final c = context.brand;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.tint(color, 0.16),
        shape: BoxShape.circle,
      ),
      child: Text(
        '$number',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: c.accent(color),
        ),
      ),
    );
  }

  List<Widget> _steps(BuildContext context, SafetyPlan plan) {
    final c = context.brand;
    final l10n = context.l10n;
    final message = planMessage(l10n, plan);
    final region = defaultCrisisRegion();
    final lines = [for (final line in region.lines) if (line.phone != null) line];

    Widget items(List<String> texts) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final text in texts)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 10),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: c.textMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(fontSize: 14.5, color: c.ink, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    Widget body(PlanStep step) => switch (step) {
      PlanStep.warningSigns => items(plan.warningSigns),
      PlanStep.coping => items(plan.coping),
      PlanStep.distractions => items(plan.distractions),
      PlanStep.safeSpace => items(plan.safeSpace),
      PlanStep.reasons => items(plan.reasons),
      PlanStep.people => Column(
        children: [
          for (final person in plan.people)
            ContactActions(contact: person, message: message),
        ],
      ),
      PlanStep.professionals => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final pro in plan.professionals)
            ContactActions(contact: pro, message: message, textToo: false),
          // The country's own lines, always: they're the plan's backstop.
          for (final line in lines.take(2))
            ContactActions(
              contact: PlanContact(name: line.name, phone: line.phone!),
              message: message,
              textToo: false,
            ),
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(TherapyScreen.route()),
            icon: const Icon(Icons.video_call_outlined, size: 19),
            label: Text(l10n.safetyPlanTherapist),
          ),
        ],
      ),
    };

    bool hasContent(PlanStep step) => switch (step) {
      PlanStep.warningSigns => plan.warningSigns.isNotEmpty,
      PlanStep.coping => plan.coping.isNotEmpty,
      PlanStep.distractions => plan.distractions.isNotEmpty,
      PlanStep.people => plan.people.isNotEmpty,
      PlanStep.professionals => true,
      PlanStep.safeSpace => plan.safeSpace.isNotEmpty,
      PlanStep.reasons => plan.reasons.isNotEmpty,
    };

    return [
      Text(
        l10n.safetyPlanSubtitle,
        style: TextStyle(fontSize: 14, color: c.textMuted, height: 1.55),
      ),
      if (plan.reachablePeople.isNotEmpty) ...[
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => showReachPeopleSheet(context, plan),
            icon: const Icon(Icons.favorite_rounded, size: 19),
            label: Text(l10n.safetyPlanReachPeople),
          ),
        ),
      ],
      const SizedBox(height: 18),
      for (final (i, step) in PlanStep.values.indexed)
        if (hasContent(step))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              decoration: BoxDecoration(
                color: c.card,
                border: Border.all(color: c.border, width: 1.2),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _stepNumber(context, i + 1, step.color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          step.title(l10n),
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  body(step),
                ],
              ),
            ),
          ),
      const SizedBox(height: 6),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _edit,
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: Text(l10n.safetyPlanEdit),
        ),
      ),
      const SizedBox(height: 10),
      Text(
        [
          if (plan.updatedAt != null)
            l10n.safetyPlanUpdated(formatDate(plan.updatedAt!.toLocal())),
          l10n.safetyPlanPrivate,
        ].join(' · '),
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12.5, color: c.textMuted),
      ),
    ];
  }

  /// The emergency number, always at the bottom.
  Widget _emergency(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final number = defaultCrisisRegion().emergency;
    return Material(
      color: c.tint(Pillars.red, 0.08),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => openPlanLink(context, Uri(scheme: 'tel', path: number)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.call_rounded, color: Pillars.red),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.crisisCallEmergency(number),
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.crisisEmergencyHint,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: c.textMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
