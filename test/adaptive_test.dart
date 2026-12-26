import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yournotalone/adaptive/dialogs.dart';
import 'package:yournotalone/adaptive/icons.dart';
import 'package:yournotalone/adaptive/menus.dart';
import 'package:yournotalone/adaptive/message.dart';
import 'package:yournotalone/adaptive/pickers.dart';
import 'package:yournotalone/adaptive/segmented.dart';
import 'package:yournotalone/adaptive/sheets.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/unsaved_work.dart';

/// The iPhone look and the Android look, each test run once per platform.
final _both = TargetPlatformVariant(
  {TargetPlatform.iOS, TargetPlatform.android},
);
final _iosOnly = TargetPlatformVariant.only(TargetPlatform.iOS);

bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

/// An empty screen under the app's theme; returns a context inside it.
Future<BuildContext> _pumpScreen(WidgetTester tester) async {
  late BuildContext screen;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) {
            screen = context;
            return const SizedBox.expand();
          },
        ),
      ),
    ),
  );
  return screen;
}

void main() {
  testWidgets('the theme: system font and no ripples on iPhone only',
      (tester) async {
    final theme = buildAppTheme();
    if (_ios) {
      expect(theme.platform, TargetPlatform.iOS);
      expect(theme.textTheme.bodyMedium!.fontFamily, 'CupertinoSystemText');
      expect(theme.splashFactory, NoSplash.splashFactory);
      expect(theme.cupertinoOverrideTheme!.primaryColor, BrandColors.light.blue);
    } else {
      expect(theme.textTheme.bodyMedium!.fontFamily, 'Poppins');
      expect(theme.splashFactory, isNot(NoSplash.splashFactory));
      expect(theme.cupertinoOverrideTheme, isNull);
    }
  }, variant: _both);

  testWidgets('Android theme is exactly what it was before the iPhone look',
      (tester) async {
    // Built for iOS and for Android on the same machine: only the iOS one
    // differs from the plain theme.
    final android = buildAppTheme(Brightness.light, TargetPlatform.android);
    expect(android.platform, TargetPlatform.android);
    expect(android.textTheme.bodyMedium!.fontFamily, 'Poppins');
    expect(
      android.elevatedButtonTheme.style!.minimumSize!.resolve({}),
      const Size.fromHeight(52),
    );
    expect(android.inputDecorationTheme.filled, isFalse);
    expect(android.adaptationMap, isEmpty);
  });

  testWidgets('an alert is iOS\'s on iPhone and Material\'s on Android',
      (tester) async {
    final context = await _pumpScreen(tester);
    final answer = showAppAlert<String>(
      context,
      title: 'Delete entry?',
      body: 'This can\'t be undone.',
      actions: const [
        AlertAction('Cancel', 'cancel', cancel: true),
        AlertAction('Delete', 'delete', destructive: true),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoAlertDialog), _ios ? findsOneWidget : findsNothing);
    expect(find.byType(AlertDialog), _ios ? findsNothing : findsOneWidget);
    expect(find.text('Delete entry?'), findsOneWidget);
    if (_ios) {
      final delete = tester.widget<CupertinoDialogAction>(
        find.widgetWithText(CupertinoDialogAction, 'Delete'),
      );
      expect(delete.isDestructiveAction, isTrue);
    }
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(await answer, 'delete');
  }, variant: _both);

  testWidgets('confirmAction is true only for the confirm button',
      (tester) async {
    final context = await _pumpScreen(tester);
    var confirmed = confirmAction(
      context,
      title: 'Log out?',
      cancelLabel: 'Cancel',
      confirmLabel: 'Log out',
      destructive: true,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await confirmed, isFalse);

    confirmed = confirmAction(
      context,
      title: 'Log out?',
      cancelLabel: 'Cancel',
      confirmLabel: 'Log out',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(await confirmed, isTrue);
  }, variant: _both);

  testWidgets('three buttons stack with Cancel last on iPhone',
      (tester) async {
    final context = await _pumpScreen(tester);
    showAppAlert<int>(
      context,
      title: 'Edited elsewhere',
      actions: const [
        AlertAction('Cancel', 0, cancel: true),
        AlertAction('Keep both', 1),
        AlertAction('Replace', 2),
      ],
    );
    await tester.pumpAndSettle();
    final labels = [
      for (final action in tester.widgetList<CupertinoDialogAction>(
        find.byType(CupertinoDialogAction),
      ))
        ((action.child as Text).data),
    ];
    expect(labels, ['Keep both', 'Replace', 'Cancel']);
  }, variant: _iosOnly);

  testWidgets('a message: a top banner on iPhone, a SnackBar on Android',
      (tester) async {
    final context = await _pumpScreen(tester);
    var undone = false;
    showAppMessage(
      context,
      'Hidden for a month',
      actionLabel: 'Undo',
      onAction: () => undone = true,
    );
    await tester.pumpAndSettle();
    expect(find.text('Hidden for a month'), findsOneWidget);
    expect(find.byType(SnackBar), _ios ? findsNothing : findsOneWidget);
    if (_ios) {
      // Under the status bar, not along the bottom.
      final top = tester.getTopLeft(find.text('Hidden for a month')).dy;
      expect(top, lessThan(200));
    }
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undone, isTrue);
  }, variant: _both);

  testWidgets('the iPhone banner goes by itself, and a new one replaces it',
      (tester) async {
    final context = await _pumpScreen(tester);
    showAppMessage(context, 'First');
    await tester.pumpAndSettle();
    showAppMessage(context, 'Second');
    await tester.pumpAndSettle();
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsNothing);
  }, variant: _iosOnly);

  testWidgets('dates: iOS wheels with Done on iPhone, the calendar on Android',
      (tester) async {
    final context = await _pumpScreen(tester);
    final picked = pickDate(
      context,
      initialDate: DateTime(2026, 5, 10, 15, 30),
      firstDate: DateTime(2026),
      lastDate: DateTime(2026, 12, 31),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), _ios ? findsOneWidget : findsNothing);
    expect(find.byType(DatePickerDialog), _ios ? findsNothing : findsOneWidget);
    await tester.tap(find.text(_ios ? 'Done' : 'OK'));
    await tester.pumpAndSettle();
    expect(await picked, DateTime(2026, 5, 10));
  }, variant: _both);

  testWidgets('times: iOS wheels on iPhone, the clock on Android',
      (tester) async {
    final context = await _pumpScreen(tester);
    final picked = pickTime(
      context,
      initialTime: const TimeOfDay(hour: 22, minute: 15),
      helpText: 'Lights out',
    );
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), _ios ? findsOneWidget : findsNothing);
    expect(find.byType(TimePickerDialog), _ios ? findsNothing : findsOneWidget);
    await tester.tap(find.text(_ios ? 'Done' : 'OK'));
    await tester.pumpAndSettle();
    expect(await picked, const TimeOfDay(hour: 22, minute: 15));
  }, variant: _both);

  testWidgets('cancelling the iPhone wheels returns nothing', (tester) async {
    final context = await _pumpScreen(tester);
    final picked = pickTime(
      context,
      initialTime: const TimeOfDay(hour: 7, minute: 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await picked, isNull);
  }, variant: _iosOnly);

  testWidgets('an editor opens as an iOS sheet on iPhone, a page on Android',
      (tester) async {
    final context = await _pumpScreen(tester);
    late BuildContext inner;
    pushEditor<void>(context, (c) {
      inner = c;
      return const Scaffold(body: Text('Editor'));
    });
    await tester.pumpAndSettle();
    expect(find.text('Editor'), findsOneWidget);
    expect(
      ModalRoute.of(inner),
      _ios ? isA<CupertinoSheetRoute<void>>() : isA<MaterialPageRoute<void>>(),
    );
    expect(isEditorSheet(inner), _ios);
  }, variant: _both);

  testWidgets('a sheet with unsaved writing won\'t swipe away; a clean one does',
      (tester) async {
    final context = await _pumpScreen(tester);
    // Opens empty, as a new journal entry does; then the first letter.
    final dirty = ValueNotifier(false);
    pushEditor<void>(
      context,
      (_) => ValueListenableBuilder<bool>(
        valueListenable: dirty,
        builder: (_, unsaved, _) => UnsavedWorkGuard(
          hasUnsavedWork: unsaved,
          child: const Scaffold(body: Center(child: Text('Dear diary'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    dirty.value = true;
    await tester.pumpAndSettle();

    await tester.drag(find.text('Dear diary'), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.text('Dear diary'), findsOneWidget, reason: 'held while dirty');

    dirty.value = false;
    await tester.pumpAndSettle();
    await tester.drag(find.text('Dear diary'), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.text('Dear diary'), findsNothing, reason: 'clean swipes away');
  }, variant: _iosOnly);

  testWidgets('an action menu is an iOS action sheet with Cancel apart',
      (tester) async {
    final context = await _pumpScreen(tester);
    final chosen = showActionMenu<String>(
      context,
      title: 'Morning walk',
      actions: const [MenuAction('Remove download', 'remove', destructive: true)],
    );
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoActionSheet), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Remove download'));
    await tester.pumpAndSettle();
    expect(await chosen, 'remove');
  }, variant: _iosOnly);

  testWidgets('a long list: search narrows it, a tick marks the current one',
      (tester) async {
    final context = await _pumpScreen(tester);
    final chosen = chooseFromList<String>(
      context,
      title: 'Where do you live?',
      selected: 'GR',
      searchHint: 'Search',
      choices: const [
        ListChoice('GR', 'Greece'),
        ListChoice('KE', 'Kenya'),
        ListChoice('GB', 'United Kingdom', searchText: 'UK'),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(CupertinoIcons.checkmark), findsOneWidget);
    await tester.enterText(find.byType(CupertinoSearchTextField), 'uk');
    await tester.pumpAndSettle();
    expect(find.text('Greece'), findsNothing);
    await tester.tap(find.text('United Kingdom'));
    await tester.pumpAndSettle();
    expect(await chosen, 'GB');
  }, variant: _iosOnly);

  testWidgets('a pull-down menu picks from a row', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: ChoiceMenu<String>(
              choices: const [
                ListChoice('system', 'Match my phone'),
                ListChoice('dark', 'Dark'),
              ],
              selected: 'system',
              onSelected: (value) => picked = value,
              builder: (context, open) => CupertinoButton(
                onPressed: open,
                child: const Text('Appearance'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(picked, 'dark');
  }, variant: _iosOnly);

  testWidgets('a segmented control reports the segment tapped',
      (tester) async {
    int? goal;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: AppSegmented<int>(
              segments: {for (var g = 1; g <= 7; g++) g: '$g'},
              selected: 3,
              onChanged: (value) => goal = value,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    expect(goal, 5);
  }, variant: _iosOnly);

  testWidgets('system icons are Apple\'s on iPhone, Material\'s on Android',
      (tester) async {
    expect(SysIcons.check, _ios ? CupertinoIcons.checkmark : Icons.check_rounded);
    expect(
      SysIcons.forward,
      _ios ? CupertinoIcons.chevron_forward : Icons.arrow_forward_ios_rounded,
    );
  }, variant: _both);
}
