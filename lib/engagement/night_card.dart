import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../design/components.dart';
import '../design/illustration.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../discover/recs_cohort.dart';
import '../discover/taste_store.dart';
import '../l10n/l10n.dart';
import '../onboarding/plan_answers.dart';
import 'next_step.dart';

/// Today between midnight and five, in place of the day's practice and
/// progress: one quiet thing for getting back to sleep (the tool for lying
/// awake, for those who can open it), and nothing else to do.
class NightCard extends StatelessWidget {
  const NightCard({super.key, required this.now, required this.premium});

  final DateTime now;
  final bool premium;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TasteStore.instance,
    builder: (context, _) {
      final step = chooseNextStep(
        now: now,
        premium: premium,
        goals: userGoals(),
        answers: PlanAnswers.current(),
        personalise: personaliseSuggestions(),
      );
      if (step == null) return const SizedBox.shrink();
      final l10n = context.l10n;
      final item = step.item;
      // Always the calm blue, whatever the item's own pillar: nothing
      // bright at three in the morning.
      const pillar = Pillar.meditate;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroCard(
            pillar: pillar,
            eyebrow: l10n.nightCardTitle,
            title: item.title,
            body: step.line(l10n),
            bodyLines: 3,
            action: item.minutes == null
                ? l10n.todayStart
                : l10n.todayStartMinutes(item.minutes!),
            actionIcon: item.premium && !premium
                ? Icons.lock_rounded
                : SysIcons.play,
            art: SceneArt(
              Scene.rest,
              size: HeroCard.artSize,
              on: context.tone(pillar),
            ),
            onTap: () => openContent(context, item, source: 'home:night'),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: NotForMeButton(item: item, source: 'home:night'),
          ),
        ],
      );
    },
  );
}
