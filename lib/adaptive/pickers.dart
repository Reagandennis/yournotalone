import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../brand.dart';
import '../l10n/l10n.dart';

/// Asks for a day between [firstDate] and [lastDate]; null when cancelled.
/// The day comes back at midnight, as Material's picker returns it.
///
/// Android: the Material calendar, as before. iPhone: iOS's wheels in a
/// panel from the bottom, with Cancel and Done.
Future<DateTime?> pickDate(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
}) async {
  if (!context.isCupertino) {
    return showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: helpText,
    );
  }
  final first = DateUtils.dateOnly(firstDate);
  final last = DateUtils.dateOnly(lastDate);
  var initial = DateUtils.dateOnly(initialDate);
  if (initial.isBefore(first)) initial = first;
  if (initial.isAfter(last)) initial = last;
  final picked = await _wheelPanel(
    context,
    title: helpText,
    initial: initial,
    picker: (onChanged) => CupertinoDatePicker(
      mode: CupertinoDatePickerMode.date,
      initialDateTime: initial,
      minimumDate: first,
      maximumDate: last,
      onDateTimeChanged: onChanged,
    ),
  );
  return picked == null ? null : DateUtils.dateOnly(picked);
}

/// Asks for a time of day; null when cancelled. Android: the Material
/// clock, as before. iPhone: iOS's wheels, in 12 or 24 hours as the phone
/// is set.
Future<TimeOfDay?> pickTime(
  BuildContext context, {
  required TimeOfDay initialTime,
  String? helpText,
}) async {
  if (!context.isCupertino) {
    return showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: helpText,
    );
  }
  final initial = DateTime(2000, 1, 1, initialTime.hour, initialTime.minute);
  final use24h = MediaQuery.alwaysUse24HourFormatOf(context);
  final picked = await _wheelPanel(
    context,
    title: helpText,
    initial: initial,
    picker: (onChanged) => CupertinoDatePicker(
      mode: CupertinoDatePickerMode.time,
      initialDateTime: initial,
      use24hFormat: use24h,
      onDateTimeChanged: onChanged,
    ),
  );
  return picked == null ? null : TimeOfDay.fromDateTime(picked);
}

/// The panel the wheels sit in: Cancel, an optional title and Done across
/// the top. Done returns what the wheels show; Cancel or a tap outside,
/// null.
Future<DateTime?> _wheelPanel(
  BuildContext context, {
  required String? title,
  required DateTime initial,
  required Widget Function(ValueChanged<DateTime> onChanged) picker,
}) {
  var value = initial;
  return showCupertinoModalPopup<DateTime>(
    context: context,
    builder: (popupContext) {
      final c = popupContext.brand;
      final l10n = popupContext.l10n;
      return Container(
        color: c.sheet,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: c.border, width: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.of(popupContext).pop(),
                      child: Text(l10n.commonCancel),
                    ),
                    Expanded(
                      child: Text(
                        title ?? '',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    CupertinoButton(
                      onPressed: () => Navigator.of(popupContext).pop(value),
                      child: Text(
                        l10n.commonDone,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 216,
                child: picker((v) => value = v),
              ),
            ],
          ),
        ),
      );
    },
  );
}
