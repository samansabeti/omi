// The home-balance-card test at the free limit: which sheet opens by itself, when, its phone exit, the
// push link and events.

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
import 'package:omi/pages/home/widgets/home_balance_sheet.dart';
import 'package:omi/pages/home/widgets/home_balance_visual.dart';
import 'package:omi/pages/on_device/free_cap_sheet.dart';
import 'package:omi/pages/settings/transcription_settings_page.dart';
import 'package:omi/providers/capture_provider.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/auth/auth_token_result.dart' show AuthSessionSnapshot;
import 'package:omi/services/capture/phone_transcription_choice.dart';
import 'package:omi/services/experiments/free_tier_on_device_stt_gate.dart';
import 'package:omi/services/experiments/home_balance_experiment.dart';
import 'package:omi/services/experiments/server_experiments.dart';
import 'package:omi/services/freemium_transcription_service.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/analytics/analytics_manager.dart';
import 'package:omi/utils/platform/platform_manager.dart';
import 'package:omi/widgets/freemium_switch_dialog.dart';

import '../../helpers/render_shells.dart';
import '../../spine/c7_registry_test.dart' show RecordingAdapter;

class _Capture extends Fake implements CaptureProvider {
  @override
  bool get freemiumThresholdReached => false;
  @override
  bool get freemiumRequiresUserAction => false;
}

/// With `--dart-define=OMI_RENDER_OUTPUT=<dir>` it writes the PR evidence PNGs.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final balanceSheet = find.byType(HomeBalanceSheet);
  final todaysSheet = find.byType(FreeCapSheet);
  final phone = find.byKey(const Key('home_balance_phone'));
  late RecordingAdapter analytics;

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
  });
  tearDown(() {
    PromptQueue.instance.reset();
    AnalyticsManager.resetForTesting();
  });

  Future<void> assign(WidgetTester tester, String? arm) => tester.runAsync(() async {
        const session = AuthSessionSnapshot(ownerUid: 'render-uid', generation: 1);
        ServerExperiments.instance.debugConfigure(
          keys: const [HomeBalanceExperiment.enabledFlag],
          session: () => session,
          fetch: (_) async => ApiSuccess(
              [if (arm != null) GeneratedExperimentAssignment(arm: arm, key: HomeBalanceExperiment.enabledFlag)]),
        );
        ServerExperiments.instance.refreshIfDue();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });

  UsageProvider usage({bool spent = true}) {
    final provider = UsageProvider(subscriptionRequest: () async => null)
      ..debugSetSubscription(UserSubscriptionResponse(
        subscription: Subscription(plan: PlanType.basic, status: SubscriptionStatus.active),
        transcriptionSecondsUsed: spent ? 18000 : 600,
        transcriptionSecondsLimit: 18000,
        wordsTranscribedUsed: 0,
        insightsGainedUsed: 0,
        trialEligible: true,
        transcriptionAllowance: spent
            ? const TranscriptionAllowanceSnapshot(
                mode: 'on_device', reason: 'plan_allowance_exhausted', remainingSeconds: 0)
            : const TranscriptionAllowanceSnapshot(
                mode: 'managed', reason: 'plan_within_allowance', remainingSeconds: 17400),
      ))
      ..debugSetAvailablePlans({
        'plans': [
          {'id': 'price_y', 'plan_id': 'unlimited_v2', 'interval': 'year', 'unit_amount': 26991, 'currency': 'usd'},
        ],
      });
    addTearDown(provider.dispose);
    return provider;
  }

  Future<void> home(WidgetTester tester, UsageProvider provider, {Brightness brightness = Brightness.light}) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpHomeShell(tester,
        brightness: brightness,
        viewport: const Size(402, 874),
        providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)]);
  }

  BuildContext context() => globalNavigatorKey.currentContext!;
  Iterable<Map<String, Object>> sent(String name) => analytics.events.where((e) => e.$1 == name).map((e) => e.$2);

  FreemiumSwitchHandler handler() {
    final handler = FreemiumSwitchHandler();
    addTearDown(handler.dispose);
    return handler;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.tap(find.byType(OmiCloseButton));
    await settleRenderFrames(tester);
  }

  for (final arm in ['control', null]) {
    testWidgets('$arm keeps today\'s limit sheet', (tester) async {
      await assign(tester, arm);
      await home(tester, usage());
      handler().checkAndShowPaywall(context(), _Capture());
      await settleRenderFrames(tester, frames: 12);
      expect(balanceSheet, findsNothing);
      expect(todaysSheet, findsOneWidget);
      if (arm == 'control') await captureRenderFrameWithShadows(tester, '22-control-limit-sheet');
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('the balance sheet opens by itself at the limit (${brightness.name})', (tester) async {
      await assign(tester, 'test');
      await home(tester, usage(), brightness: brightness);
      handler().checkAndShowPaywall(context(), _Capture());
      await settleRenderFrames(tester, frames: 12);
      expect(balanceSheet, findsOneWidget);
      expect(todaysSheet, findsNothing);
      expect(find.text('Try Unlimited Free'), findsOneWidget);
      expect(find.text('Transcribe on this phone'), findsOneWidget);
      // The phone takes over with the next recording, so it does not write "right now" yet.
      expect(find.byType(HomeBalanceVisual), findsOneWidget);
      expect(find.text('This phone'), findsOneWidget);
      expect(find.text('Right now'), findsNothing);
      expect(sent('Paywall Opened').single, containsPair('source', 'free_cap'));
      await captureRenderFrameWithShadows(tester, '12-limit-sheet-${brightness.name}');
      await close(tester);
      expect(sent('Free Cap Sheet Choice').single, containsPair('choice', 'dismissed'));
      expect(sent('Plan Balance Sheet Choice'), isEmpty);
    });
  }

  testWidgets('minutes left: nothing opens by itself', (tester) async {
    await assign(tester, 'test');
    await home(tester, usage(spent: false));
    expect(handler().checkAndShowPaywall(context(), _Capture()), isFalse);
    await settleRenderFrames(tester, frames: 12);
    expect(balanceSheet, findsNothing);
  });

  testWidgets('a limit reached in the pocket waits for the next open, then shows once a month', (tester) async {
    await assign(tester, 'test');
    await home(tester, usage());
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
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
    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    PromptQueue.instance.pump();
    await settleRenderFrames(tester, frames: 12);
    expect(balanceSheet, findsOneWidget);
    await close(tester);
    expect(second.checkAndShowPaywall(context(), _Capture()), isFalse);
  });

  testWidgets('it goes before announcements and waits out a recording', (tester) async {
    await assign(tester, 'test');
    await home(tester, usage());
    var recording = true;
    PromptQueue.instance.blocked = () => recording;
    PromptQueue.instance.enqueue('news', PromptPriority.normal, show: (_) async {});
    handler().checkAndShowPaywall(context(), _Capture());
    await settleRenderFrames(tester);
    expect(balanceSheet, findsNothing);
    expect(PromptQueue.instance.pendingIds, [kFreeLimitPromptId, 'news']);
    recording = false;
    PromptQueue.instance.pump();
    await settleRenderFrames(tester, frames: 12);
    expect(balanceSheet, findsOneWidget);
  });

  testWidgets('a sheet opened from the card at 0 does not open by itself again', (tester) async {
    await assign(tester, 'test');
    await home(tester, usage());
    await tester.tap(find.byKey(const Key('home_balance_card')));
    await settleRenderFrames(tester, frames: 12);
    expect(balanceSheet, findsOneWidget);
    expect(phone, findsOneWidget);
    await close(tester);
    expect(sent('Plan Balance Sheet Choice').single, containsPair('choice', 'dismissed'));
    expect(handler().checkAndShowPaywall(context(), _Capture()), isFalse);
  });

  testWidgets('Transcribe on this phone opens the phone setup', (tester) async {
    await assign(tester, 'test');
    await home(tester, usage());
    handler().checkAndShowPaywall(context(), _Capture());
    await settleRenderFrames(tester, frames: 12);
    await tester.ensureVisible(phone);
    await tester.tap(phone);
    await settleRenderFrames(tester, frames: 12);
    expect(balanceSheet, findsNothing);
    expect(find.byType(TranscriptionSettingsPage), findsOneWidget);
    expect(sent('Free Cap Sheet Choice').single, containsPair('choice', 'transcribe_on_phone'));
  });

  testWidgets('once the phone transcribes, the exit only closes the sheet', (tester) async {
    await assign(tester, 'test');
    await PhoneTranscriptionChoice.adopt(
        const CustomSttConfig(provider: SttProvider.onDeviceWhisper, language: 'en'), SharedPreferencesUtil());
    await home(tester, usage());
    handler().checkAndShowPaywall(context(), _Capture());
    await settleRenderFrames(tester, frames: 12);
    expect(find.text('Right now'), findsOneWidget);
    await tester.ensureVisible(phone);
    await tester.tap(phone);
    await settleRenderFrames(tester, frames: 12);
    expect(balanceSheet, findsNothing);
    expect(find.byType(TranscriptionSettingsPage), findsNothing);
  });

  testWidgets('the push link opens it again in the same month, and nothing once the limit is gone', (tester) async {
    await assign(tester, 'test');
    await home(tester, usage());
    for (var tap = 0; tap < 2; tap++) {
      await openHomeDeepLink(context(), HomeDeepLink.parse('/free-limit')!, openSettings: () async {});
      await settleRenderFrames(tester, frames: 12);
      expect(balanceSheet, findsOneWidget);
      expect(phone, findsOneWidget);
      await close(tester);
    }
    expect(sent('Paywall Opened').map((e) => e['source']), ['free_limit_push', 'free_limit_push']);
    await home(tester, usage(spent: false));
    await openHomeDeepLink(context(), HomeDeepLink.parse('/free-limit')!, openSettings: () async {});
    await settleRenderFrames(tester, frames: 12);
    expect(balanceSheet, findsNothing);
  });
}
