import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../brand.dart';
import '../courses/course_catalog.dart';
import '../courses/course_progress.dart';
import '../courses/course_screen.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../rhythm/rhythm.dart';
import '../rhythm/rhythm_card.dart';

/// Today's "Keep going": the week's rhythm and the course in progress as
/// one card, a row each. Either can be missing; with neither there is
/// nothing to show and the caller leaves the card out.
class KeepGoingCard extends StatelessWidget {
  const KeepGoingCard({
    super.key,
    this.rhythm,
    this.onRhythm,
    this.course,
    this.courseSuggested = false,
  });

  final Rhythm? rhythm;
  final VoidCallback? onRhythm;
  final Course? course;

  /// The course is one picked for them, not one they've started.
  final bool courseSuggested;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final rhythm = this.rhythm;
    final course = this.course;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rhythm != null) _rhythmRow(context, rhythm),
          if (rhythm != null && course != null)
            Divider(height: 1, thickness: 1, color: c.border),
          if (course != null) _courseRow(context, course),
        ],
      ),
    );
  }

  Widget _rhythmRow(BuildContext context, Rhythm r) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    return Semantics(
      button: true,
      label: l10n.rhythmCardSemantics(
        rhythmHeadline(r, l10n),
        rhythmDetail(r, l10n),
      ),
      excludeSemantics: true,
      child: InkWell(
        onTap: onRhythm,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, 14, Space.m, Space.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rhythmHeadline(r, l10n),
                          style: t.heading.copyWith(fontSize: 17),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          rhythmDetail(r, l10n),
                          style: t.caption.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Icon(SysIcons.chevronRight, size: 22, color: c.textMuted),
                ],
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(right: Space.xs),
                child: RhythmWeek(rhythm: r),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _courseRow(BuildContext context, Course course) {
    final c = context.brand;
    final t = context.type;
    return ValueListenableBuilder(
      valueListenable: CourseStore.instance,
      builder: (context, _, _) {
        final progress = CourseStore.instance.of(course);
        return MergeSemantics(
          child: InkWell(
            onTap: () => Navigator.of(context).push(CourseScreen.route(course)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Space.l, 14, Space.m, 14),
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: progress.done.length / course.days.length,
                          strokeWidth: 3.5,
                          color: c.accent(course.accent),
                          backgroundColor: c.tint(course.accent, 0.16),
                        ),
                        Icon(
                          course.icon,
                          size: 20,
                          color: c.accent(course.accent),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          course.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.heading.copyWith(fontSize: 17),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          courseStatusLine(
                            course,
                            progress,
                            context.l10n,
                            now: DateTime.now(),
                            suggested: courseSuggested,
                          ),
                          style: t.caption.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Icon(SysIcons.chevronRight, size: 22, color: c.textMuted),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
