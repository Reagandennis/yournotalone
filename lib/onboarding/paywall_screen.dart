import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../adaptive/dialogs.dart';
import '../adaptive/icons.dart';
import '../adaptive/message.dart';
import '../adaptive/spinner.dart';
import '../auth/auth_ui.dart';
import '../billing/paywall_copy.dart';
import '../billing/pricing_copy.dart';
import '../billing/purchases_service.dart';
import '../brand.dart';
import '../design/components.dart';
import '../design/content_look.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../home/home_ui.dart';
import '../home/mood_face.dart';
import '../home/mood_history_screen.dart';
import '../home/mood_scale.dart';
import '../l10n/l10n.dart';
import '../legal/legal_content.dart';
import '../legal/legal_screen.dart';
import 'first_week_plan.dart';
import 'onboarding_ui.dart';

class _PlanRow {
  const _PlanRow(this.label, this.free, this.premium);

  final String label;

  /// null → not included; text (e.g. 'Limited') → shown instead of a check.
  final String? free;
  final String? premium;

  static const included = '✓';
}

/// [n] free, as a table cell ("2 free").
String _free(AppLocalizations l10n, int n) => l10n.paywallCellFree(n);

/// All [n], as a table cell ("All 20").
String _all(AppLocalizations l10n, int n) => l10n.paywallCellAll(n);

// Keep this honest: every row here is checked against what the app
// actually gates. Journaling, reminders and urge surfing are free, so they
// are not sold as Premium. The first three rows are the ones that differ
// most, because only those show until "See everything" is tapped.
List<_PlanRow> _rows(AppLocalizations l10n) {
  // Counted from what the app offers, so the table can't fall behind the
  // catalogue: it said "1 free · All 13" sounds when there were 24.
  (String, String) counts(ContentKind kind) {
    final items = [
      for (final item in contentIndex)
        if (item.kind == kind) item,
    ];
    final free = items.where((item) => !item.premium).length;
    return (_free(l10n, free), _all(l10n, items.length));
  }

  final meditations = counts(ContentKind.meditation);
  final sounds = counts(ContentKind.sound);
  final prompts = counts(ContentKind.prompt);
  return [
    _PlanRow(l10n.paywallRowMeditations, meditations.$1, meditations.$2),
    _PlanRow(
      l10n.paywallRowMoodHistory,
      l10n.paywallCellLastDays(freeMoodHistoryDays),
      l10n.paywallCellFullHistory,
    ),
    _PlanRow(l10n.paywallRowSounds, sounds.$1, sounds.$2),
    _PlanRow(l10n.paywallRowPrompts, prompts.$1, prompts.$2),
    _PlanRow(l10n.paywallRowRecovery, null, _PlanRow.included),
    _PlanRow(l10n.paywallRowCheckins, _PlanRow.included, _PlanRow.included),
    _PlanRow(l10n.paywallRowReminders, _PlanRow.included, _PlanRow.included),
    _PlanRow(
      l10n.paywallRowUrgeSurfing,
      _PlanRow.included,
      _PlanRow.included,
    ),
  ];
}

const _rowsShownFolded = 3;

/// Premium paywall shown at the end of onboarding and from upgrade
/// prompts. Sells the RevenueCat offering (weekly / monthly / yearly);
/// when the store isn't reachable it falls back to a static preview.
class PaywallScreen extends StatefulWidget {
  const PaywallScreen({
    super.key,
    required this.checkin,
    this.fromOnboarding = false,
    this.extraData = const {},
    this.source = 'settings',
    this.packages,
    this.plan,
  });

  /// The plan onboarding just built: when given, the paywall offers to
  /// open all of *it*, not Premium in the abstract.
  final FirstWeekPlan? plan;

  /// The wellbeing check-in answer: saved when onboarding completes, and
  /// what the headline speaks to.
  final String checkin;

  /// True only on the last step of onboarding. When false — an upgrade from
  /// Settings or an upgrade sheet — finishing pops back to where the user
  /// was instead of resetting them to a fresh Home tab.
  final bool fromOnboarding;

  /// Answers gathered earlier in onboarding that still need saving with the
  /// rest (the therapy offer collects some before this screen).
  final Map<String, dynamic> extraData;

  /// Where this view came from ("onboarding", "settings", "sheet:sounds",
  /// "nudge:mood3"), so the funnel can be read per entry point.
  final String source;

  /// Injectable so the plan picker and trial timeline can be exercised
  /// without a store. Null means ask RevenueCat.
  final List<Package>? packages;

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  bool _loading = false;

  /// Until the store has said whether this account already has Premium,
  /// the buy button waits. On a device someone has just signed in to, the
  /// answer arrives a moment after sign-in; selling them a trial in that
  /// moment ends in Play's "already owned" error.
  bool _checking = true;

  /// Set once this screen has decided how it ends, so a purchase, a
  /// restore and the entitlement listener can't each finish it.
  bool _done = false;

  /// Leaving on the free plan at the end of onboarding: saving the choice.
  bool _finishingFree = false;

  bool _expanded = false;
  List<Package> _packages = const [];
  Package? _selected;

  @override
  void initState() {
    super.initState();
    _metric('paywall.shown');
    PurchasesService.instance.isPro.addListener(_onEntitlement);
    _check();
  }

  @override
  void dispose() {
    PurchasesService.instance.isPro.removeListener(_onEntitlement);
    super.dispose();
  }

  void _metric(String name, {String? plan, bool? trial}) {
    Sentry.metrics.count(name, 1, attributes: {
      'source': SentryAttribute.string(widget.source),
      'checkin': SentryAttribute.string(widget.checkin),
      if (widget.plan != null)
        'first_week': SentryAttribute.string(
          widget.plan!.course?.id ?? 'sessions',
        ),
      if (plan != null) 'plan': SentryAttribute.string(plan),
      if (trial != null) 'trial': SentryAttribute.string(trial ? 'yes' : 'no'),
    });
  }

  /// Nobody is sold Premium who already has it.
  Future<void> _check() async {
    final pro = await PurchasesService.instance.refreshEntitlement();
    if (!mounted) return;
    if (pro || isPremiumUser()) {
      await _alreadyPremium();
      return;
    }
    setState(() => _checking = false);
    await _loadOffering();
  }

  /// The entitlement can land while this screen is open — RevenueCat
  /// finishing the sign-in switch, or a purchase made on another device.
  /// A purchase or restore made here reports its own result instead.
  void _onEntitlement() {
    if (PurchasesService.instance.isPro.value && !_loading) {
      _alreadyPremium();
    }
  }

  Future<void> _alreadyPremium() async {
    if (_done || !mounted) return;
    showAppMessage(context, context.l10n.paywallAlreadyPremium);
    await _finish('premium');
  }

  Future<void> _loadOffering() async {
    final List<Package> ordered;
    if (widget.packages != null) {
      ordered = widget.packages!;
    } else {
      final offering = await PurchasesService.instance.currentOffering();
      if (!mounted || offering == null) return;
      ordered = [
        offering.weekly,
        offering.monthly,
        offering.annual,
      ].whereType<Package>().toList();
    }
    final preferred = preferredPlan(widget.checkin);
    setState(() {
      _packages = ordered;
      _selected = ordered.isEmpty
          ? null
          : ordered.firstWhere(
              (p) => p.packageType == preferred,
              orElse: () => ordered.last,
            );
    });
  }

  /// Saves the choice and leaves. During onboarding that means handing over
  /// to Home; afterwards it means going back to whatever the user was doing
  /// when they decided to upgrade.
  Future<void> _finish(String planChoice) async {
    if (_done) return;
    _done = true;
    final data = {
      ...widget.extraData,
      'wellbeing_checkin': widget.checkin,
      'plan_choice': planChoice,
    };
    if (widget.fromOnboarding) {
      await completeOnboarding(context, data);
    } else {
      await saveOnboardingAnswers(data);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _finishFree() async {
    _metric('paywall.dismissed');
    // Outside onboarding "maybe later" is just a dismissal — it must not
    // record a downgrade for someone who already pays.
    if (!widget.fromOnboarding) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    // Saving to the account can take a while on a slow connection: the
    // button tapped says it's working. The purchase button used to spin
    // instead, as if a purchase had started, while this one sat grey.
    setState(() => _finishingFree = true);
    await _finish('free');
    if (mounted) setState(() => _finishingFree = false);
  }

  Future<void> _buy() async {
    final package = _selected;
    if (package == null) {
      showAppMessage(context, context.l10n.paywallPurchasesUnavailable);
      return;
    }
    setState(() => _loading = true);
    try {
      final pro = await PurchasesService.instance.purchase(package);
      if (pro && mounted) {
        _metric(
          'paywall.purchased',
          plan: package.packageType.name,
          trial: trialDays(package) != null,
        );
        await _finish('premium');
        return;
      }
      // Purchase went through but the entitlement didn't come back — that's
      // almost always a product↔entitlement mapping gap in RevenueCat.
      debugPrint('Purchase completed but "$proEntitlementId" is not active. '
          'Check the product\'s Associated Entitlements in RevenueCat.');
      if (mounted) {
        showAppMessage(context, context.l10n.paywallNotActivated);
      }
    } catch (e) {
      if (isAlreadyOwnedError(e) && mounted && await _confirmMoveHere()) {
        // The store account already subscribes — typically a subscriber
        // on a new device whose entitlement hadn't loaded yet. Attach the
        // subscription to this account rather than report a failure. Asked
        // first: on a shared phone the store account may pay for someone
        // else, and restoring moves their subscription here.
        try {
          if (await PurchasesService.instance.restore() && mounted) {
            await _finish('premium');
            return;
          }
        } catch (restoreError) {
          debugPrint('Restore after already-owned failed: $restoreError');
        }
      }
      final message =
          mounted ? purchaseErrorMessage(e, context.l10n) : null;
      if (message != null && mounted) {
        showAppMessage(context, message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<bool> _confirmMoveHere() async {
    final l10n = context.l10n;
    final store = defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS
        ? 'App Store'
        : 'Google Play';
    final yes = await confirmAction(
      context,
      title: l10n.paywallAlreadyOwnedTitle,
      body: l10n.paywallAlreadyOwnedBody(store),
      cancelLabel: l10n.commonNotNow,
      confirmLabel: l10n.paywallAlreadyOwnedAction,
    );
    return yes;
  }

  Future<void> _restore() async {
    setState(() => _loading = true);
    try {
      final pro = await PurchasesService.instance.restore();
      if (pro && mounted) {
        _metric('paywall.restored');
        await _finish('premium');
        return;
      }
      if (mounted) {
        showAppMessage(context, context.l10n.paywallNoPurchases);
      }
    } catch (e) {
      final message =
          mounted ? purchaseErrorMessage(e, context.l10n) : null;
      if (message != null && mounted) {
        showAppMessage(context, message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _packageName(Package p) => switch (p.packageType) {
        PackageType.weekly => context.l10n.paywallPlanWeekly,
        PackageType.monthly => context.l10n.paywallPlanMonthly,
        PackageType.annual => context.l10n.paywallPlanYearly,
        _ => p.storeProduct.title,
      };

  String _packageNote(Package p) => switch (p.packageType) {
        PackageType.weekly => context.l10n.paywallPerWeek,
        PackageType.monthly => context.l10n.paywallPerMonth,
        PackageType.annual => context.l10n.paywallPerYear,
        _ => '',
      };

  String _periodSuffix(Package p) => switch (p.packageType) {
        PackageType.weekly => context.l10n.billingSuffixWeek,
        PackageType.monthly => context.l10n.billingSuffixMonth,
        PackageType.annual => context.l10n.billingSuffixYear,
        _ => '',
      };

  Package? _byType(PackageType type) {
    for (final p in _packages) {
      if (p.packageType == type) return p;
    }
    return null;
  }

  /// Percent saved by going yearly instead of 12 months of monthly.
  int? get _savingsPercent {
    final monthly = _byType(PackageType.monthly);
    final yearly = _byType(PackageType.annual);
    if (monthly == null || yearly == null) return null;
    final monthlyTotal = monthly.storeProduct.price * 12;
    final yearlyPrice = yearly.storeProduct.price;
    if (monthlyTotal <= 0 || yearlyPrice >= monthlyTotal) return null;
    return ((1 - yearlyPrice / monthlyTotal) * 100).round();
  }

  /// The plan's first session, when it needs no payment: what "free"
  /// means on this screen, said by name.
  ContentItem? get _freeFirst {
    final first = widget.plan?.first;
    return first == null || first.premium ? null : first;
  }

  bool get _dayOneFree => _freeFirst != null;

  /// What was just built for them: the plan by name, the first session
  /// that is theirs either way, and how much of the rest Premium opens.
  Widget _planCard(FirstWeekPlan plan) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final first = _freeFirst;
    final lead = plan.course != null && plan.courseItems.isNotEmpty
        ? plan.courseItems.first
        : plan.first;
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: Space.s),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: c.ink),
          ),
          const SizedBox(width: Space.s),
          Expanded(
            child: Text(
              text,
              style: t.caption.copyWith(fontSize: 13, color: c.ink),
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(Space.l),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border),
        borderRadius: BorderRadius.circular(Radii.hero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (lead != null) ...[
                IconHolder(icon: lead.icon, pillar: pillarOf(lead)),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.paywallPlanCardEyebrow.toUpperCase(),
                      style: t.caption.copyWith(
                        color: c.textMuted,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      plan.course?.title ?? l10n.planTitle,
                      style: t.heading,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xs),
          if (first != null)
            line(SysIcons.check, l10n.paywallDayOneFree(first.title)),
          if (plan.lockedCount > 0)
            line(
              Icons.lock_outline_rounded,
              l10n.paywallPlanLocked(plan.lockedCount),
            ),
        ],
      ),
    );
  }

  Widget _faces() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final (i, level) in moodLevels.indexed) ...[
          if (i != 0) const SizedBox(width: 10),
          MoodFace(level: level, size: 40),
        ],
      ],
    );
  }

  Widget _trust() {
    final c = context.brand;
    final l10n = context.l10n;
    final items = [
      l10n.paywallTrustTherapists,
      l10n.paywallTrustPrivate,
      l10n.paywallTrustCancel,
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: c.card,
              border: Border.all(color: c.border, width: 1.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(SysIcons.check, size: 14, color: c.blue),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    item,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _planPicker() {
    final c = context.brand;
    final savings = _savingsPercent;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, p) in _packages.indexed) ...[
            if (i != 0) const SizedBox(width: 10),
            Expanded(
              child: Material(
                color: _selected == p ? c.tint(Pillars.black, 0.04) : c.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: _selected == p ? c.ink : c.border,
                    width: _selected == p ? 1.6 : 1.2,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _selected = p),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 14,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: [
                        Text(
                          _packageName(p),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.storeProduct.priceString,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          p.packageType == PackageType.annual
                              ? perMonthLabel(p, context.l10n)
                              : _packageNote(p),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: c.textMuted,
                          ),
                        ),
                        if (p.packageType == PackageType.annual &&
                            savings != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.tint(Pillars.yellow, 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              context.l10n.paywallSave(savings),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.5,
                                color: c.ink,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// How the trial goes, day by day, so nobody has to wonder when the
  /// charge lands. The day-N-minus-two reminder is a real notification,
  /// scheduled by TrialReminder once the trial is active.
  Widget _timeline(Package p, int days) {
    final steps = trialTimeline(
      days,
      p.storeProduct.priceString,
      _periodSuffix(p),
      context.l10n,
    );
    final c = context.brand;
    const accents = [Pillars.red, Pillars.blue, Pillars.yellow];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: c.tint(Pillars.black, 0.04),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          for (final (i, step) in steps.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 22,
                    child: Column(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.only(top: 3),
                          decoration: BoxDecoration(
                            color: c.art(accents[i % accents.length]),
                            shape: BoxShape.circle,
                          ),
                        ),
                        if (i != steps.length - 1)
                          Expanded(
                            child: Container(
                              width: 2,
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              color: c.border,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            step.day,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: c.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            step.detail,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: c.textMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _cell(String? value, {required bool premium}) {
    final c = context.brand;
    final color = premium ? c.ink : c.textMuted;
    if (value == null) {
      return Icon(SysIcons.remove, size: 18, color: c.border);
    }
    if (value == _PlanRow.included) {
      return Icon(SysIcons.check, size: 19, color: color);
    }
    return Text(
      value,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: premium ? FontWeight.w600 : FontWeight.w400,
        color: color,
        height: 1.2,
      ),
    );
  }

  List<Widget> _table() {
    final c = context.brand;
    final l10n = context.l10n;
    final all = _rows(l10n);
    final rows = _expanded ? all : all.take(_rowsShownFolded).toList();
    return [
      Row(
        children: [
          const Expanded(child: SizedBox()),
          SizedBox(
            width: 64,
            child: Text(
              l10n.paywallColumnFree,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.textMuted,
              ),
            ),
          ),
          Container(
            width: 76,
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: c.tint(Pillars.black, 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              l10n.paywallColumnPremium,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      for (final (i, row) in rows.indexed) ...[
        if (i != 0) Divider(height: 1, color: c.border),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  row.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: c.ink,
                    height: 1.35,
                  ),
                ),
              ),
              SizedBox(
                width: 64,
                child: Center(child: _cell(row.free, premium: false)),
              ),
              SizedBox(
                width: 76,
                child: Center(child: _cell(row.premium, premium: true)),
              ),
            ],
          ),
        ),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _expanded = !_expanded),
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          icon: Icon(
            _expanded
                ? SysIcons.arrowUp
                : SysIcons.arrowDown,
            size: 18,
          ),
          label: Text(
            _expanded ? l10n.paywallShowLess : l10n.paywallSeeEverything,
          ),
        ),
      ),
    ];
  }

  /// The App Store requires the terms and privacy policy to be one tap
  /// away wherever a subscription is sold (guideline 3.1.2).
  Widget _legalLinks() {
    final c = context.brand;
    Widget link(String label, LegalDoc doc) => TextButton(
          key: ValueKey('paywall-legal-${doc.title}'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => LegalScreen(doc: doc)),
          ),
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            foregroundColor: c.textMuted,
            // The app's own type, so the links aren't set in the phone's
            // default face next to everything else.
            textStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 12,
              decoration: TextDecoration.underline,
            ),
          ),
          child: Text(label),
        );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        link(context.l10n.paywallTerms, termsOfService),
        Text('·', style: TextStyle(color: c.textMuted)),
        link(context.l10n.paywallPrivacy, privacyPolicy),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final copy = paywallCopy(widget.checkin, l10n);
    final selected = _selected;
    final trial = selected == null ? null : trialLabel(selected, l10n);
    final days = selected == null ? null : trialDays(selected);
    return OnboardingScaffold(
      dismissible: !widget.fromOnboarding,
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AuthSubmitButton(
            label: selected != null
                ? (trial != null
                    ? l10n.paywallTryFreeFor(trial)
                    : l10n.paywallStartPremiumPrice(
                        selected.storeProduct.priceString,
                      ))
                : l10n.paywallStartPremium,
            loading: _loading || _checking,
            onPressed: _finishingFree ? null : _buy,
          ),
          const SizedBox(height: 4),
          Text(
            selected != null
                ? (trial != null
                    ? l10n.paywallThenPriceCancelAnytime(
                        '${selected.storeProduct.priceString}'
                        '${_periodSuffix(selected)}',
                      )
                    : l10n.paywallPriceCancelAnytime(
                        '${selected.storeProduct.priceString}'
                        '${_periodSuffix(selected)}',
                      ))
                : l10n.paywallCancelAnytime,
            style: TextStyle(fontSize: 12, color: c.textMuted),
          ),
          const SizedBox(height: 2),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: _loading || _finishingFree ? null : _finishFree,
                child: _finishingFree
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: AppSpinner(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _dayOneFree
                                ? l10n.paywallStartFree
                                : l10n.paywallContinueFree,
                          ),
                        ],
                      )
                    : Text(
                        !widget.fromOnboarding
                            ? l10n.paywallMaybeLater
                            : _dayOneFree
                            ? l10n.paywallStartFree
                            : l10n.paywallContinueFree,
                      ),
              ),
              Text(
                '·',
                style: TextStyle(color: c.textMuted),
              ),
              TextButton(
                onPressed: _loading || _finishingFree ? null : _restore,
                child: Text(l10n.paywallRestore),
              ),
            ],
          ),
          _legalLinks(),
        ],
      ),
      children: [
        if (widget.plan == null) ...[
          _faces(),
          const SizedBox(height: Space.l),
        ],
        Semantics(
          header: true,
          child: Text(
            switch (widget.plan) {
              final p? when p.course != null =>
                l10n.paywallPlanHeadlineCourse(p.course!.title),
              _? => l10n.paywallPlanHeadline,
              null => copy.headline,
            },
            style: context.type.display,
          ),
        ),
        const SizedBox(height: Space.s),
        Text(
          copy.detail,
          style: context.type.body.copyWith(color: c.textMuted),
        ),
        if (widget.plan case final p?) ...[
          const SizedBox(height: Space.l),
          _planCard(p),
        ],
        const SizedBox(height: Space.l),
        _trust(),
        if (_packages.isNotEmpty) ...[
          const SizedBox(height: 22),
          _planPicker(),
        ] else ...[
          const SizedBox(height: 22),
          Text(
            introOfferSentence,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
        ],
        if (selected != null && days != null) ...[
          const SizedBox(height: 16),
          _timeline(selected, days),
        ],
        const SizedBox(height: 24),
        ..._table(),
        const SizedBox(height: 4),
        Text(
          l10n.paywallTherapyNote,
          style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.5),
        ),
      ],
    );
  }
}
