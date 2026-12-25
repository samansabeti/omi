// Home's free-minutes balance card and sheet: who sees them, every balance, checkout and events.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:clock/clock.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:omi/backend/http/api_result.dart';
import 'package:omi/backend/preferences.dart';
import 'package:omi/backend/schema/bt_device/bt_device.dart';
import 'package:omi/backend/schema/gen/experiments_wire.g.dart' show GeneratedExperimentAssignment;
import 'package:omi/models/custom_stt_config.dart';
import 'package:omi/models/home_balance.dart';
import 'package:omi/models/stt_provider.dart';
import 'package:omi/models/subscription.dart';
import 'package:omi/models/transcription_allowance.dart';
import 'package:omi/pages/home/widgets/home_balance_card.dart';
import 'package:omi/pages/home/widgets/home_balance_light.dart';
import 'package:omi/pages/home/widgets/home_balance_sheet.dart';
import 'package:omi/pages/home/widgets/home_balance_visual.dart';
import 'package:omi/pages/on_device/free_cap_sheet.dart';
import 'package:omi/pages/paywall/paywall_checkout.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/auth/auth_token_result.dart' show AuthSessionSnapshot;
import 'package:omi/services/capture/phone_transcription_choice.dart';
import 'package:omi/services/experiments/home_balance_experiment.dart';
import 'package:omi/services/experiments/server_experiments.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/analytics/analytics_manager.dart';
import 'package:omi/utils/platform/platform_manager.dart';

import '../../helpers/render_shells.dart';
import '../../spine/c7_registry_test.dart' show RecordingAdapter;

/// Home's balance of free cloud minutes in the real Home shell. With
/// `--dart-define=OMI_RENDER_OUTPUT=<dir>` it writes the PR evidence PNGs.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final card = find.byKey(const Key('home_balance_card'));
  final now = DateTime(2026, 12, 25, 9, 41);
  late RecordingAdapter analytics;

  setUpAll(loadFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({'uid': 'render-uid'});
    PackageInfo.setMockInitialValues(
        appName: 'Omi Test', packageName: 'com.omi.test', version: '1.0.0', buildNumber: '1', buildSignature: '');
    await SharedPreferencesUtil.init();
    PlatformManager.initializeForLocalHarness();
    HomeBalanceSlot.resetSession();
    analytics = RecordingAdapter();
    AnalyticsManager.configure(analytics);
    await AnalyticsManager.init();
  });
  tearDown(AnalyticsManager.resetForTesting);

  Future<void> assign(String? arm, {String? payload}) async {
    const session = AuthSessionSnapshot(ownerUid: 'render-uid', generation: 1);
    ServerExperiments.instance.debugConfigure(
      keys: const [HomeBalanceExperiment.enabledFlag],
      session: () => session,
      fetch: (_) async => ApiSuccess([
        if (arm != null)
          GeneratedExperimentAssignment(arm: arm, key: HomeBalanceExperiment.enabledFlag, payloadJson: payload),
      ]),
    );
    ServerExperiments.instance.refreshIfDue();
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  UsageProvider usage(
    int secondsLeft, {
    bool trial = true,
    PlanType? plan,
    TranscriptionAllowanceSnapshot? allowance,
    bool prices = true,
    FreeMinutesWarningSnapshot? warning,
  }) =>
      withClock(Clock.fixed(now), () {
        final provider = UsageProvider()
          ..debugSetSubscription(UserSubscriptionResponse(
            subscription: Subscription(plan: plan ?? PlanType.basic, status: SubscriptionStatus.active),
            transcriptionSecondsUsed: 18000 - secondsLeft,
            transcriptionSecondsLimit: 18000,
            wordsTranscribedUsed: 0,
            insightsGainedUsed: 0,
            trialEligible: trial,
            freeMinutesWarning: warning,
            transcriptionAllowance: allowance ??
                (secondsLeft > 0
                    ? TranscriptionAllowanceSnapshot(
                        mode: 'managed', reason: 'plan_within_allowance', remainingSeconds: secondsLeft)
                    : const TranscriptionAllowanceSnapshot(
                        mode: 'on_device', reason: 'plan_allowance_exhausted', remainingSeconds: 0)),
          ));
        if (prices) {
          provider.debugSetAvailablePlans({
            'plans': [
              {'id': 'price_y', 'plan_id': 'unlimited_v2', 'interval': 'year', 'unit_amount': 26991, 'currency': 'usd'},
              {'id': 'price_m', 'plan_id': 'unlimited_v2', 'interval': 'month', 'unit_amount': 2999, 'currency': 'usd'},
            ],
          });
        }
        addTearDown(provider.dispose);
        return provider;
      });

  Future<void> phoneTookOver() => PhoneTranscriptionChoice.adopt(
        const CustomSttConfig(provider: SttProvider.onDeviceWhisper, language: 'en'),
        SharedPreferencesUtil(),
      );

  Future<void> home(WidgetTester tester, UsageProvider provider, {Brightness brightness = Brightness.light}) =>
      withClock(
        Clock.fixed(now),
        () => pumpHomeShell(tester,
            brightness: brightness,
            viewport: const Size(402, 874),
            providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)]),
      );

  Future<void> sheet(
    WidgetTester tester,
    UsageProvider provider, {
    Brightness brightness = Brightness.light,
    HomeBalanceCheckout? checkout,
  }) =>
      withClock(
        Clock.fixed(now),
        () => pumpSheetOnShell(tester, (context) => showHomeBalanceSheet(context, checkout: checkout),
            brightness: brightness,
            viewport: const Size(402, 874),
            providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)]),
      );

  group('balance', () {
    HomeBalance? of(UsageProvider provider, {DateTime? at}) =>
        withClock(Clock.fixed(at ?? now), () => HomeBalance.of(provider));

    test('every second left rounds up to a minute, and 0 only when nothing is left', () {
      for (var minutes = 300; minutes >= 1; minutes--) {
        expect(of(usage(minutes * 60))!.minutesLeft, minutes);
        expect(of(usage(minutes * 60 - 59))!.minutesLeft, minutes);
      }
      expect(of(usage(0))!.minutesLeft, 0);
    });

    test('low starts at the threshold', () {
      HomeBalanceState state(int minutes) => of(usage(minutes * 60))!.state(30);
      expect(state(31), HomeBalanceState.available);
      expect(state(30), HomeBalanceState.low);
      expect(state(1), HomeBalanceState.low);
      expect(state(0), HomeBalanceState.usedUp);
    });

    test('no balance without monthly minutes to state', () {
      TranscriptionAllowanceSnapshot allowance(String mode, String reason) =>
          TranscriptionAllowanceSnapshot(mode: mode, reason: reason, remainingSeconds: 600);
      expect(of(usage(600, plan: PlanType.unlimitedV2)), isNull);
      expect(of(usage(600, allowance: allowance('managed', 'support_credit'))), isNull);
      expect(of(usage(600, allowance: allowance('managed', 'byok'))), isNull);
      expect(of(usage(600, allowance: allowance('on_device', 'allowance_unavailable'))), isNull);
      expect(
          of(usage(600,
              allowance: const TranscriptionAllowanceSnapshot(
                  mode: 'managed',
                  reason: 'plan_within_allowance',
                  remainingSeconds: 600,
                  monthlyCloudMinutes: false))),
          isNull);
    });

    test("last month's minutes are never shown in the new month", () {
      final provider = usage(600);
      expect(of(provider, at: DateTime.utc(2026, 12, 31, 23, 59)), isNotNull);
      expect(of(provider, at: DateTime.utc(2027, 1, 1)), isNull);
      expect(of(provider)!.resetsAt.toUtc(), DateTime.utc(2027, 1, 1));
    });

    test('basic only when the phone has taken over', () async {
      expect(of(usage(0))!.onBasic, isFalse);
      await phoneTookOver();
      expect(of(usage(0))!.onBasic, isTrue);
      expect(of(usage(60))!.onBasic, isFalse);
    });
  });

  testWidgets('control and accounts outside the test keep today\'s Home', (tester) async {
    for (final arm in ['control', null, 'unknown']) {
      await tester.runAsync(() => assign(arm));
      await home(tester, usage(600));
      expect(card, findsNothing, reason: '$arm');
    }
    expect(analytics.events.where((e) => '$e'.contains('Balance')), isEmpty);
  });

  for (final (minutes, slug) in [(190, '20-control-home-190'), (0, '21-control-home-0')]) {
    testWidgets('control at $minutes minutes', (tester) async {
      await tester.runAsync(() => assign('control'));
      if (minutes == 0) await phoneTookOver();
      await home(tester, usage(minutes * 60));
      expect(card, findsNothing);
      expect(find.byKey(const ValueKey('plan_choice_row')), minutes == 0 ? findsOneWidget : findsNothing);
      await captureRenderFrameWithShadows(tester, slug);
    });
  }

  testWidgets("the card replaces today's row of used free minutes, which control keeps", (tester) async {
    final row = find.byKey(const ValueKey('free_minutes_row'));
    await SharedPreferencesUtil().btDeviceAdd(BtDevice(name: 'Omi', id: 'AA:BB', type: DeviceType.omi, rssi: 0));
    int seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
    for (final arm in ['control', 'test']) {
      await tester.runAsync(() => assign(arm));
      await home(
        tester,
        usage(
          90 * 60,
          warning: FreeMinutesWarningSnapshot(
            usedSeconds: 210 * 60,
            limitSeconds: 300 * 60,
            periodEnd: seconds(DateTime.utc(2027, 1, 1)),
            asOf: seconds(now),
          ),
        ),
      );
      expect(row, arm == 'control' ? findsOneWidget : findsNothing, reason: arm);
      expect(card, arm == 'control' ? findsNothing : findsOneWidget, reason: arm);
    }
  });

  for (final brightness in Brightness.values) {
    final theme = brightness.name;
    for (final (minutes, slug) in [(300, '01-home-300'), (190, '02-home-190'), (30, '03-home-30'), (0, '05-home-0')]) {
      testWidgets('Home at $minutes minutes ($theme)', (tester) async {
        await tester.runAsync(() => assign('test'));
        if (minutes == 0) await phoneTookOver();
        await home(tester, usage(minutes * 60), brightness: brightness);
        expect(card, findsOneWidget);
        expect(find.text('$minutes min left', findRichText: true), findsOneWidget);
        expect(find.text(minutes == 0 ? 'On basic transcription' : 'Free plan'), findsOneWidget);
        expect(find.text('Resets Jan 1'), findsOneWidget);
        expect(tester.widget<HomeBalanceLitBar>(find.byType(HomeBalanceLitBar)).fraction, minutes / 300);
        expect(tester.getSize(card).height, closeTo(106, 1));
        expect(find.byKey(const ValueKey('plan_choice_row')), findsNothing);
        await captureRenderFrameWithShadows(tester, '$slug-$theme');
      });
    }

    testWidgets('the sheet before the limit ($theme)', (tester) async {
      await tester.runAsync(() => assign('test'));
      await sheet(tester, usage(1800), brightness: brightness);
      expect(find.text('Try Unlimited Free'), findsOneWidget);
      expect(find.text(r'7 days free, then US$22.49/mo, US$269.91 billed yearly'), findsOneWidget);
      expect(find.byType(HomeBalanceVisual), findsOneWidget);
      expect(find.byKey(const Key('home_balance_phone')), findsNothing);
      await captureRenderFrameWithShadows(tester, '04-sheet-before-$theme');
    });

    testWidgets('the sheet after the limit ($theme)', (tester) async {
      await tester.runAsync(() => assign('test'));
      await phoneTookOver();
      await sheet(tester, usage(0), brightness: brightness);
      expect(find.text('Choose how to keep transcribing until Jan 1.'), findsOneWidget);
      expect(find.text('Right now'), findsOneWidget);
      expect(find.text('At 0 minutes'), findsNothing);
      expect(find.byKey(const Key('home_balance_phone')), findsOneWidget);
      await captureRenderFrameWithShadows(tester, '06-sheet-after-$theme');
    });
  }

  testWidgets('the card counts once per state and a tap opens the sheet once', (tester) async {
    await tester.runAsync(() => assign('test'));
    Iterable<Map<String, Object>> sent(String name) => analytics.events.where((e) => e.$1 == name).map((e) => e.$2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final provider = usage(1800);
    await home(tester, provider);
    await settleRenderFrames(tester);
    expect(sent('Plan Balance Card Shown').single, containsPair('state', 'low'));
    expect(sent('Plan Balance Card Shown').single, containsPair('remaining_minutes', 30));
    await withClock(Clock.fixed(now), () async {
      await tester.tap(card);
      await tester.tap(card, warnIfMissed: false);
      await settleRenderFrames(tester);
    });
    expect(find.byType(HomeBalanceSheet), findsOneWidget);
    expect(sent('Paywall Opened').single, containsPair('source', 'home_balance'));
    await tester.tap(find.byType(OmiCloseButton));
    await settleRenderFrames(tester);
    expect(sent('Plan Balance Sheet Choice').single, containsPair('choice', 'dismissed'));
    expect(sent('Plan Balance Card Shown'), hasLength(1));
  });

  group('shrinking', () {
    final upgrade = find.descendant(of: card, matching: find.text('Upgrade'));
    double height(WidgetTester tester) => tester.getSize(card).height;

    Future<void> open(WidgetTester tester, {int minutes = 190, String? payload}) async {
      await tester.runAsync(() => assign('test', payload: payload));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await home(tester, usage(minutes * 60));
    }

    Future<void> away(WidgetTester tester, Duration time) async {
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await withClock(Clock.fixed(DateTime.now().add(time)), () async {
        for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
      });
      await settleRenderFrames(tester);
    }

    testWidgets('full for three seconds, then it moves smoothly to the minutes and the bar', (tester) async {
      await open(tester);
      expect(height(tester), closeTo(106, 1));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      final heights = [height(tester)];
      for (var i = 0; i < 36; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        heights.add(height(tester));
      }
      for (var i = 1; i < heights.length; i++) {
        expect(heights[i], lessThanOrEqualTo(heights[i - 1]));
        expect(heights[i - 1] - heights[i], lessThan(12), reason: 'frame $i of $heights');
      }
      expect(heights.last, closeTo(HomeBalanceCard.thinHeight, 1));
      expect(upgrade, findsNothing);
      expect(find.text('Free plan'), findsNothing);
      expect(find.text('190 min left', findRichText: true), findsOneWidget);
      final bar = tester.getRect(find.byType(HomeBalanceLitBar));
      final minutes = tester.getRect(find.byKey(const Key('home_balance_left')));
      expect(bar.left, greaterThan(minutes.right));
      expect(bar.center.dy, closeTo(minutes.center.dy, 1));
    });

    testWidgets('partway the bar slides beside the minutes without crossing them', (tester) async {
      await open(tester);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      for (var i = 0; i <= 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final minutes = tester.getRect(find.byKey(const Key('home_balance_left')));
        expect(tester.getRect(find.byType(HomeBalanceLitBar)).overlaps(minutes), isFalse, reason: 'frame $i');
      }
      await captureRenderFrameWithShadows(tester, '31-shrinking');
    });

    testWidgets('a tap on the thin card opens the sheet', (tester) async {
      await open(tester);
      await settleRenderFrames(tester, frames: 50);
      expect(height(tester), closeTo(HomeBalanceCard.thinHeight, 1));
      await withClock(Clock.fixed(now), () async {
        await tester.tap(card);
        await settleRenderFrames(tester);
      });
      expect(find.byType(HomeBalanceSheet), findsOneWidget);
    });

    testWidgets('a swipe shrinks it at once and keeps the balance', (tester) async {
      await open(tester);
      await tester.drag(card, const Offset(30, 0));
      await settleRenderFrames(tester);
      expect(upgrade, findsOneWidget, reason: 'a nudge springs back');
      expect(height(tester), closeTo(106, 1));
      await tester.drag(card, const Offset(-160, 0));
      await settleRenderFrames(tester);
      expect(height(tester), closeTo(HomeBalanceCard.thinHeight, 1));
      expect(find.byType(HomeBalanceSheet), findsNothing);
    });

    testWidgets('it waits while the reader is further down the list', (tester) async {
      await open(tester);
      final list = tester.state<ScrollableState>(find.ancestor(of: card, matching: find.byType(Scrollable)).first);
      list.position.jumpTo(20);
      await settleRenderFrames(tester, frames: 60);
      expect(height(tester), closeTo(106, 1));
      list.position.jumpTo(0);
      await settleRenderFrames(tester, frames: 25);
      expect(height(tester), closeTo(HomeBalanceCard.thinHeight, 1));
    });

    testWidgets('a swipe up shrinks it too', (tester) async {
      await open(tester);
      await tester.drag(card, const Offset(0, -40));
      await settleRenderFrames(tester, frames: 9);
      expect(height(tester), closeTo(HomeBalanceCard.thinHeight, 1));
      expect(find.byType(HomeBalanceSheet), findsNothing);
    });

    testWidgets('coming back to the app shows it full again', (tester) async {
      await open(tester);
      await settleRenderFrames(tester, frames: 50);
      expect(upgrade, findsNothing);
      await away(tester, const Duration(minutes: 1));
      expect(upgrade, findsOneWidget);
      await settleRenderFrames(tester, frames: 50);
      expect(upgrade, findsNothing);
    });

    testWidgets('the rule can space the full card out', (tester) async {
      await open(tester, payload: '{"full_every_minutes": 1440}');
      expect(upgrade, findsOneWidget);
      await settleRenderFrames(tester, frames: 50);
      await away(tester, const Duration(hours: 5));
      expect(upgrade, findsNothing);
      await away(tester, const Duration(hours: 25));
      expect(upgrade, findsOneWidget);
    });

    testWidgets('the rule sets how long it stays full, and 0 keeps it thin', (tester) async {
      await open(tester, payload: '{"full_seconds": 0}');
      expect(upgrade, findsNothing);
      expect(height(tester), closeTo(HomeBalanceCard.thinHeight, 1));
    });

    testWidgets('without animations it changes in one step', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await open(tester);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(height(tester), closeTo(HomeBalanceCard.thinHeight, 1));
    });

    for (final brightness in Brightness.values) {
      for (final minutes in [300, 190, 30, 0]) {
        testWidgets('thin at $minutes minutes (${brightness.name})', (tester) async {
          await tester.runAsync(() => assign('test', payload: '{"full_seconds": 0}'));
          if (minutes == 0) await phoneTookOver();
          await home(tester, usage(minutes * 60), brightness: brightness);
          expect(find.text('$minutes min left', findRichText: true), findsOneWidget);
          expect(tester.widget<HomeBalanceLitBar>(find.byType(HomeBalanceLitBar)).fraction, minutes / 300);
          await captureRenderFrameWithShadows(tester, '30-thin-$minutes-${brightness.name}');
        });
      }
    }
  });

  testWidgets('used up before the phone took over: the card and sheet do not say it transcribes now', (tester) async {
    await tester.runAsync(() => assign('test'));
    await sheet(tester, usage(0));
    expect(find.text('This phone'), findsOneWidget);
    expect(find.text('Right now'), findsNothing);
    expect(find.text('On basic transcription'), findsNothing);
  });

  testWidgets('used up with a provider of their own never says basic', (tester) async {
    await tester.runAsync(() => assign('test'));
    await SharedPreferencesUtil().saveCustomSttConfig(const CustomSttConfig(provider: SttProvider.deepgram));
    await sheet(tester, usage(0));
    expect(find.text('of 300 free minutes. Resets Jan 1.'), findsOneWidget);
    expect(find.textContaining(RegExp('basic', caseSensitive: false)), findsNothing);
    expect(find.byType(HomeBalanceVisual), findsNothing);
    expect(find.byKey(const Key('home_balance_phone')), findsNothing);
    expect(find.text('Speaker names'), findsOneWidget);
    await captureRenderFrameWithShadows(tester, '07-sheet-used-up-no-phone');
  });

  testWidgets('without a trial the button upgrades at the price', (tester) async {
    await tester.runAsync(() => assign('test'));
    await sheet(tester, usage(1800, trial: false));
    expect(find.text('Upgrade to Omi Pro'), findsOneWidget);
    expect(find.text('Try Unlimited Free'), findsNothing);
    expect(find.textContaining('days free'), findsNothing);
    await captureRenderFrameWithShadows(tester, '08-sheet-no-trial');
  });

  testWidgets('the payload changes the threshold and the visual', (tester) async {
    await tester.runAsync(() => assign('test', payload: '{"low_minutes": 60, "sheet_visual": false}'));
    expect(HomeBalanceExperiment.lowMinutes, 60);
    await sheet(tester, usage(1800));
    expect(find.byType(HomeBalanceVisual), findsNothing);
    expect(find.text('Speaker names'), findsOneWidget);
  });

  testWidgets('the primary button starts the 7-day yearly checkout and a cancelled one keeps the sheet',
      (tester) async {
    await tester.runAsync(() => assign('test'));
    final started = <FreeCapOffer>[];
    var outcome = PaywallCheckoutOutcome.cancelled;
    await sheet(tester, usage(1800), checkout: (_, offer) async {
      started.add(offer);
      return outcome;
    });
    final button = find.byKey(const Key('home_balance_upgrade'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await settleRenderFrames(tester);
    expect(started.single.trialDays, 7);
    expect(started.single.price.priceId, 'price_y');
    expect(find.byType(HomeBalanceSheet), findsOneWidget);
    outcome = PaywallCheckoutOutcome.purchased;
    await tester.tap(button);
    await settleRenderFrames(tester);
    expect(find.byType(HomeBalanceSheet), findsNothing);
  });

  testWidgets('large text and a narrow phone do not overflow', (tester) async {
    await tester.runAsync(() => assign('test'));
    final provider = usage(1800);
    await withClock(
      Clock.fixed(now),
      () => pumpRenderApp(
        tester,
        Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(2.5)),
            child: ListView(children: [
              const HomeBalanceSlot(),
              HomeBalanceSheet(usage: provider, initial: HomeBalance.of(provider)!, onStarted: (_) {}),
            ]),
          ),
        ),
        viewport: const Size(320, 568),
        providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)],
      ),
    );
    expect(card, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
