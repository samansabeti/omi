// The free-limit sheet test: the new sheet in both arms, when it opens, checkout, the push link and events.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:omi/app_globals.dart';
import 'package:omi/backend/http/api_result.dart';
import 'package:omi/backend/preferences.dart';
import 'package:omi/backend/schema/gen/experiments_wire.g.dart' show GeneratedExperimentAssignment;
import 'package:omi/models/custom_stt_config.dart';
import 'package:omi/models/stt_provider.dart';
import 'package:omi/models/subscription.dart';
import 'package:omi/models/transcription_allowance.dart';
import 'package:omi/pages/home/home_deep_links.dart';
import 'package:omi/pages/home/widgets/plan_choice_row.dart';
import 'package:omi/pages/on_device/free_cap_sheet.dart';
import 'package:omi/pages/on_device/free_limit_sheet.dart';
import 'package:omi/pages/paywall/paywall_checkout.dart';
import 'package:omi/providers/capture_provider.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/auth/auth_token_result.dart' show AuthSessionSnapshot;
import 'package:omi/services/capture/phone_transcription_choice.dart';
import 'package:omi/services/experiments/free_limit_sheet_experiment.dart';
import 'package:omi/services/experiments/free_tier_on_device_stt_gate.dart';
import 'package:omi/services/experiments/server_experiments.dart';
import 'package:omi/services/freemium_transcription_service.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/analytics/analytics_manager.dart';
import 'package:omi/utils/platform/platform_manager.dart';
import 'package:omi/widgets/freemium_switch_dialog.dart';

import '../helpers/render_shells.dart';
import '../spine/c7_registry_test.dart' show RecordingAdapter;

class _Capture extends Fake implements CaptureProvider {
  @override
  bool get freemiumThresholdReached => false;
  @override
  bool get freemiumRequiresUserAction => false;
}

/// The new sheet over the real Home. With `--dart-define=OMI_RENDER_OUTPUT=<dir>` it writes the PR
/// evidence PNGs.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final newSheet = find.byType(FreeLimitSheet);
  final upgrade = find.byKey(const Key('free_limit_upgrade'));
  final phone = find.byKey(const Key('free_limit_phone'));
  late RecordingAdapter analytics;
  late List<List<String>> asked;

  setUpAll(loadFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({'uid': 'render-uid'});
    PackageInfo.setMockInitialValues(
        appName: 'Omi Test', packageName: 'com.omi.test', version: '1.0.0', buildNumber: '1', buildSignature: '');
    await SharedPreferencesUtil.init();
    PlatformManager.initializeForLocalHarness();
    FreeTierOnDeviceSttGate.debugReset();
    FreemiumTranscriptionService().resetDialogShownFlag();
    PromptQueue.instance.reset();
    analytics = RecordingAdapter();
    AnalyticsManager.configure(analytics);
    await AnalyticsManager.init();
    asked = [];
  });
  tearDown(() {
    PromptQueue.instance.reset();
    AnalyticsManager.resetForTesting();
  });

  /// The server answers [arm] once the account reaches the limit; null is an account outside the test.
  void serve(String? arm) {
    const session = AuthSessionSnapshot(ownerUid: 'render-uid', generation: 1);
    ServerExperiments.instance.debugConfigure(
      keys: const [],
      joinedLater: const [FreeLimitSheetExperiment.enabledFlag],
      session: () => session,
      fetch: (keys) async {
        asked.add(keys);
        return ApiSuccess(
            [if (arm != null) GeneratedExperimentAssignment(arm: arm, key: FreeLimitSheetExperiment.enabledFlag)]);
      },
    );
  }

  Future<void> assign(WidgetTester tester, String? arm) async {
    serve(arm);
    await tester.runAsync(FreeLimitSheetExperiment.join);
  }

  UsageProvider usage({
    bool trial = true,
    bool prices = true,
    bool spent = true,
    PlanType plan = PlanType.basic,
    PaymentIssue? paymentIssue,
  }) {
    final provider = UsageProvider(subscriptionRequest: () async => null)
      ..debugSetSubscription(UserSubscriptionResponse(
        subscription: Subscription(plan: plan, status: SubscriptionStatus.active),
        transcriptionSecondsUsed: spent ? 18000 : 600,
        transcriptionSecondsLimit: 18000,
        wordsTranscribedUsed: 0,
        insightsGainedUsed: 0,
        trialEligible: trial,
        paymentIssue: paymentIssue,
        transcriptionAllowance: spent
            ? const TranscriptionAllowanceSnapshot(
                mode: 'on_device', reason: 'plan_allowance_exhausted', remainingSeconds: 0)
            : const TranscriptionAllowanceSnapshot(
                mode: 'managed', reason: 'plan_within_allowance', remainingSeconds: 17400),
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
  }

  Future<void> pinPhone() => PhoneTranscriptionChoice.adopt(
        const CustomSttConfig(provider: SttProvider.onDeviceWhisper, language: 'en'),
        SharedPreferencesUtil(),
      );

  Future<void> home(WidgetTester tester, UsageProvider provider, {Brightness brightness = Brightness.light}) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpHomeShell(tester,
        brightness: brightness,
        viewport: const Size(402, 874),
        providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)]);
  }

  BuildContext context() => globalNavigatorKey.currentContext!;

  Future<List<FreeLimitResult?>> open(
    WidgetTester tester,
    UsageProvider provider, {
    bool offersPhone = true,
    Brightness brightness = Brightness.light,
    FreeLimitCheckout? checkout,
  }) async {
    final results = <FreeLimitResult?>[];
    await pumpSheetOnShell(
      tester,
      (context) =>
          showFreeLimitSheet(context, usage: provider, offersPhone: offersPhone, source: 'free_cap', checkout: checkout)
              .then(results.add),
      brightness: brightness,
      viewport: const Size(402, 874),
      providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)],
    );
    return results;
  }

  Iterable<Map<String, Object>> sent(String name) => analytics.events.where((e) => e.$1 == name).map((e) => e.$2);

  FreemiumSwitchHandler handler() {
    final handler = FreemiumSwitchHandler();
    addTearDown(handler.dispose);
    return handler;
  }

  group('sheet', () {
    for (final brightness in Brightness.values) {
      final theme = brightness.name;
      testWidgets('Omi Pro or this phone ($theme)', (tester) async {
        await open(tester, usage(), brightness: brightness);
        expect(find.textContaining('5h of 5h used', findRichText: true), findsOneWidget);
        expect(find.text('Choose how to keep transcribing'), findsWidgets);
        expect(find.text('7 days free'), findsOneWidget);
        expect(find.text('Start my 7-day free trial'), findsOneWidget);
        expect(find.textContaining('269.91/year', findRichText: true), findsOneWidget);
        expect(find.text('Transcribe on this phone'), findsOneWidget);
        await captureRenderFrame(tester, '01-two-ways-$theme');
      });

      testWidgets('Omi Pro only ($theme)', (tester) async {
        await assign(tester, 'pro_only');
        await open(tester, usage(), offersPhone: false, brightness: brightness);
        expect(find.text('Keep transcribing with Omi Pro'), findsWidgets);
        expect(find.text('Without it'), findsOneWidget);
        expect(find.text('Start my 7-day free trial'), findsOneWidget);
        expect(phone, findsNothing);
        expect(find.text('This phone'), findsNothing);
        await captureRenderFrame(tester, '02-pro-only-$theme');
      });
    }

    testWidgets('no trial left: upgrade at the price, no trial words', (tester) async {
      await open(tester, usage(trial: false));
      expect(find.text('Upgrade to Omi Pro'), findsOneWidget);
      expect(find.textContaining('trial', findRichText: true), findsNothing);
      expect(find.textContaining('days free'), findsNothing);
      expect(find.textContaining('Then', findRichText: true), findsNothing);
      await captureRenderFrame(tester, '03-no-trial');
    });

    testWidgets('the primary button goes straight to the yearly checkout', (tester) async {
      final started = <FreeCapOffer>[];
      var outcome = PaywallCheckoutOutcome.cancelled;
      final results = await open(tester, usage(), checkout: (_, offer) async {
        started.add(offer);
        return outcome;
      });
      await tester.ensureVisible(upgrade);
      await tester.tap(upgrade);
      await settleRenderFrames(tester);
      expect(started.single.price.priceId, 'price_y');
      expect(started.single.trialDays, 7);
      expect(newSheet, findsOneWidget, reason: 'a checkout they left keeps the sheet');
      outcome = PaywallCheckoutOutcome.purchased;
      await tester.tap(upgrade);
      await settleRenderFrames(tester);
      expect(results, [FreeLimitResult.checkedOut]);
    });

    testWidgets('the phone and the close button end it', (tester) async {
      final chose = await open(tester, usage());
      await tester.ensureVisible(phone);
      await tester.tap(phone);
      await settleRenderFrames(tester);
      expect(chose, [FreeLimitResult.transcribeOnPhone]);
      final closed = await open(tester, usage());
      await tester.tap(find.byType(OmiCloseButton));
      await settleRenderFrames(tester);
      expect(closed, [null]);
    });

    for (final locale in ['en', 'de', 'ar', 'ta', 'ja']) {
      testWidgets('large text on a narrow phone does not overflow ($locale)', (tester) async {
        final provider = usage();
        await pumpRenderApp(
          tester,
          Builder(
            builder: (context) => Localizations.override(
              context: context,
              locale: Locale(locale),
              child: MediaQuery(
                data: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(2.5)),
                child: Scaffold(
                  body: FreeLimitSheet(
                    usage: provider,
                    offersPhone: true,
                    checkout: (_, __) async => PaywallCheckoutOutcome.cancelled,
                  ),
                ),
              ),
            ),
          ),
          viewport: const Size(320, 568),
          settleFrames: 10,
        );
        expect(newSheet, findsOneWidget);
        expect(find.textContaining('Maya'), locale == 'en' ? findsWidgets : findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    test('fits only an account whose free minutes are spent', () {
      expect(freeLimitSheetFits(usage()), isTrue);
      expect(freeLimitSheetFits(usage(spent: false)), isFalse);
      expect(
          freeLimitSheetFits(usage(
              paymentIssue: const PaymentIssue(
                  status: 'past_due', plan: PlanType.unlimited, kind: PaymentIssue.trialChargeDeclined))),
          isFalse);
    });
  });

  group('when it opens', () {
    for (final arm in ['control', null]) {
      testWidgets('$arm keeps today\'s sheet', (tester) async {
        serve(arm);
        final provider = usage();
        await home(tester, provider);
        handler().checkAndShowPaywall(context(), _Capture());
        await settleRenderFrames(tester, frames: 12);
        expect(newSheet, findsNothing);
        expect(find.byType(FreeCapSheet), findsOneWidget);
        expect(asked, [
          [FreeLimitSheetExperiment.enabledFlag]
        ]);
      });
    }

    testWidgets('the account joins at the limit and gets the new sheet in the same place', (tester) async {
      serve('two_ways');
      await home(tester, usage());
      expect(asked, isEmpty);
      handler().checkAndShowPaywall(context(), _Capture());
      await settleRenderFrames(tester, frames: 12);
      expect(newSheet, findsOneWidget);
      expect(find.byType(FreeCapSheet), findsNothing);
      expect(sent('Paywall Opened').single, containsPair('source', 'free_cap'));
      await tester.tap(find.byType(OmiCloseButton));
      await settleRenderFrames(tester);
    });

    testWidgets('minutes left, or a phone chosen in an earlier month: never asked', (tester) async {
      serve('two_ways');
      await home(tester, usage(spent: false));
      handler().checkAndShowPaywall(context(), _Capture());
      await settleRenderFrames(tester, frames: 12);
      expect(asked, isEmpty);
      await pinPhone();
      await home(tester, usage());
      handler().checkAndShowPaywall(context(), _Capture());
      await settleRenderFrames(tester, frames: 12);
      expect(asked, isEmpty);
      expect(newSheet, findsNothing);
    });

    testWidgets('a limit reached in the pocket waits for the next open, then shows once a month', (tester) async {
      await assign(tester, 'two_ways');
      final provider = usage();
      await home(tester, provider);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      final first = handler();
      expect(first.checkAndShowPaywall(context(), _Capture()), isTrue);
      PromptQueue.instance.pump();
      await tester.pump();
      expect(PromptQueue.instance.showingId, isNull);
      expect(PromptQueue.instance.pendingIds, [kFreeLimitPromptId]);

      // The app was closed before it was opened: a new handler still owes the sheet.
      first.dispose();
      expect(PromptQueue.instance.pendingIds, isEmpty);
      final second = handler();
      expect(second.checkAndShowPaywall(context(), _Capture()), isTrue);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      PromptQueue.instance.pump();
      await settleRenderFrames(tester, frames: 12);
      expect(newSheet, findsOneWidget);
      await tester.tap(find.byType(OmiCloseButton));
      await settleRenderFrames(tester);
      expect(second.checkAndShowPaywall(context(), _Capture()), isFalse);
      expect(newSheet, findsNothing);
    });

    testWidgets('it goes before announcements and waits out a recording', (tester) async {
      await assign(tester, 'pro_only');
      await home(tester, usage());
      var recording = true;
      PromptQueue.instance.blocked = () => recording;
      PromptQueue.instance.enqueue('news', PromptPriority.normal, show: (_) async {});
      handler().checkAndShowPaywall(context(), _Capture());
      await settleRenderFrames(tester);
      expect(newSheet, findsNothing);
      expect(PromptQueue.instance.pendingIds, [kFreeLimitPromptId, 'news']);
      recording = false;
      PromptQueue.instance.pump();
      await settleRenderFrames(tester, frames: 12);
      expect(newSheet, findsOneWidget);
      expect(phone, findsNothing);
      await tester.tap(find.byType(OmiCloseButton));
      await settleRenderFrames(tester);
      expect(sent('Free Cap Sheet Choice').single, containsPair('choice', 'dismissed'));
    });

    testWidgets('the push link opens it again in the same month, and nothing once the limit is gone', (tester) async {
      await assign(tester, 'two_ways');
      await home(tester, usage());
      final link = HomeDeepLink.parse('/free-limit')!;
      for (var tap = 1; tap <= 2; tap++) {
        await openHomeDeepLink(context(), link, openSettings: () async {});
        await settleRenderFrames(tester, frames: 12);
        expect(newSheet, findsOneWidget);
        expect(sent('Paywall Opened').last, containsPair('source', 'free_limit_push'));
        await tester.tap(find.byType(OmiCloseButton));
        await settleRenderFrames(tester);
      }
      await home(tester, usage(plan: PlanType.unlimitedV2, spent: false));
      await openHomeDeepLink(context(), link, openSettings: () async {});
      await settleRenderFrames(tester, frames: 12);
      expect(newSheet, findsNothing);
    });

    testWidgets("Home's row says recordings wait in the arm without the phone", (tester) async {
      await assign(tester, 'pro_only');
      await home(tester, usage());
      final row = find.byType(PlanChoiceRow);
      expect(find.descendant(of: row, matching: find.text('Keep transcribing with Omi Pro')), findsOneWidget);
      await assign(tester, 'two_ways');
      await home(tester, usage());
      expect(find.descendant(of: row, matching: find.text('Choose how to keep transcribing')), findsOneWidget);
    });
  });
}
