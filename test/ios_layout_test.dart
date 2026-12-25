// The iPhone layouts: the glass tab bar with Apple's icons, Settings as an
// iOS grouped list behind the gear, Explore under a large title with its
// search in the bar — and Android with Material's.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/home/explore_tab.dart';
import 'package:yournotalone/home/home_shell.dart';
import 'package:yournotalone/home/settings_tab.dart';

final _ios = TargetPlatformVariant.only(TargetPlatform.iOS);
final _android = TargetPlatformVariant.only(TargetPlatform.android);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
      ),
    );
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  // buildAppTheme() follows the platform the variant sets.
  Widget wrap(Widget screen) =>
      MaterialApp(theme: buildAppTheme(), home: Scaffold(body: screen));

  /// A phone-sized screen: wider than this, the tabs go down the side.
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  group('tab bar', () {
    testWidgets('iPhone: the glass bar switches tabs, with Apple\'s icons', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GlassTabBar), findsOneWidget);
      expect(find.byType(CupertinoTabBar), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byIcon(CupertinoIcons.sun_max_fill), findsOneWidget);

      // Settings is an iOS grouped list, behind the gear on You, with a
      // way back.
      await tester.tap(find.text('You').last);
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.person_fill), findsOneWidget);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoListSection), findsWidgets);
      expect(find.byType(CupertinoNavigationBarBackButton), findsOneWidget);
      await tester.tap(find.byType(CupertinoNavigationBarBackButton));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoListSection), findsNothing);

      await tester.tap(find.text('Explore').last);
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoSliverNavigationBar), findsWidgets);
      expect(find.byIcon(CupertinoIcons.compass_fill), findsOneWidget);
    }, variant: _ios);

    testWidgets('Android: the same bar, with Material\'s icons', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GlassTabBar), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(CupertinoTabBar), findsNothing);
      expect(find.byIcon(Icons.wb_sunny_rounded), findsOneWidget);

      // Settings behind the gear, with the round back button.
      await tester.tap(find.text('You').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsTab), findsOneWidget);
      expect(find.byType(CupertinoListSection), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsTab), findsNothing);
    }, variant: _android);

    testWidgets('iPad: the side rail with iOS icons', (tester) async {
      tester.view.physicalSize = const Size(1024 * 2, 768 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(GlassTabBar), findsNothing);
      expect(find.byIcon(CupertinoIcons.sun_max_fill), findsOneWidget);
    }, variant: _ios);
  });

  group('Settings', () {
    testWidgets('iPhone: grouped sections, badges, a large title',
        (tester) async {
      await tester.pumpWidget(wrap(const SettingsTab()));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoSliverNavigationBar), findsOneWidget);
      expect(find.byType(CupertinoListSection), findsWidgets);
      expect(
        find.ancestor(
          of: find.text('Appearance'),
          matching: find.byType(CupertinoListTile),
        ),
        findsOneWidget,
      );
    }, variant: _ios);

    testWidgets('iPhone: Appearance is a pull-down menu', (tester) async {
      await tester.pumpWidget(wrap(const SettingsTab()));
      await tester.pumpAndSettle();
      final row = find.text('Appearance');
      await tester.scrollUntilVisible(
        row,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoMenuItem), findsNWidgets(3));
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.descendant(
          of: find.byType(CupertinoMenuItem),
          matching: find.text('Dark'),
        ),
        findsOneWidget,
      );
    }, variant: _ios);

    testWidgets('iPhone: deleting asks in an iOS alert', (tester) async {
      await tester.pumpWidget(wrap(const SettingsTab()));
      await tester.pumpAndSettle();
      final row = find.text('Delete account');
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      expect(find.byType(CupertinoTextField), findsOneWidget);
    }, variant: _ios);

    testWidgets('Android: the cards and rows, as before', (tester) async {
      await tester.pumpWidget(wrap(const SettingsTab()));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoListSection), findsNothing);
      expect(find.byType(CupertinoSliverNavigationBar), findsNothing);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('ACCOUNT'), findsOneWidget);
    }, variant: _android);
  });

  group('Explore', () {
    testWidgets('iPhone: search sits in the large-title bar', (tester) async {
      await tester.pumpWidget(wrap(const ExploreTab()));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoSliverNavigationBar), findsOneWidget);
      final field = find.byType(CupertinoSearchTextField);
      expect(field, findsOneWidget);

      // Until search is on, the bar takes the tap and the field ignores
      // it — so the tap lands on the bar, as a finger would.
      await tester.tap(field, warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'sleep');
      await tester.pumpAndSettle();

      expect(find.text('Nothing matches that yet.'), findsNothing);
      expect(find.byType(ListTile), findsWidgets);

      await tester.enterText(field, 'zzqqxx');
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches that yet.'), findsOneWidget);
    }, variant: _ios);

    testWidgets('Android: the search bar opens the search page',
        (tester) async {
      await tester.pumpWidget(wrap(const ExploreTab()));
      await tester.pumpAndSettle();

      expect(find.byType(CupertinoSliverNavigationBar), findsNothing);
      expect(find.byType(CupertinoSearchTextField), findsNothing);
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'zzqqxx');
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches that yet.'), findsOneWidget);
    }, variant: _android);
  });
}
