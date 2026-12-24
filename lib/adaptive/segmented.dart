import 'package:flutter/cupertino.dart';

import '../brand.dart';
import 'haptics.dart';

/// A short choice between a few options, as an iOS segmented control: the
/// brand's card colour slides under the [selected] segment. [selected] may
/// be null for "none of these" (a date picked some other way).
///
/// iPhone only: on Android the call site keeps its Material chips.
class AppSegmented<T extends Object> extends StatelessWidget {
  const AppSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  /// Each value and its label, in order.
  final Map<T, String> segments;
  final T? selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return CupertinoSlidingSegmentedControl<T>(
      groupValue: selected,
      backgroundColor: c.tint(Pillars.black, 0.08),
      thumbColor: c.isDark ? c.sheet : c.card,
      children: {
        for (final MapEntry(:key, :value) in segments.entries)
          key: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight:
                    key == selected ? FontWeight.w600 : FontWeight.w500,
                color: c.ink,
              ),
            ),
          ),
      },
      onValueChanged: (value) {
        if (value == null) return;
        Haptics.selection();
        onChanged(value);
      },
    );
  }
}
