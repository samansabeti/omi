// The free Pro week: who sees it, each screen, when the app opens one by itself, checkout and events.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:clock/clock.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:omi/backend/http/api/pro_week.dart';
import 'package:omi/backend/http/api_result.dart';
import 'package:omi/backend/preferences.dart';
import 'package:omi/backend/schema/gen/experiments_wire.g.dart' show GeneratedExperimentAssignment;
import 'package:omi/backend/schema/gen/pro_week_wire.g.dart';
import 'package:omi/models/subscription.dart';
import 'package:omi/pages/conversations/home/home_locked_row.dart';
import 'package:omi/pages/conversations/home/home_model.dart';
import 'package:omi/pages/paywall/paywall_checkout.dart';
import 'package:omi/pages/pro_week/pro_week_gift_sheet.dart';
import 'package:omi/pages/pro_week/pro_week_line.dart';
import 'package:omi/pages/pro_week/pro_week_parts.dart';
import 'package:omi/pages/pro_week/pro_week_screens.dart';
import 'package:omi/pages/pro_week/pro_week_speakers_card.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/auth/auth_token_result.dart' show AuthSessionSnapshot;
import 'package:omi/services/experiments/pro_week_experiment.dart';
import 'package:omi/services/experiments/server_experiments.dart';
import 'package:omi/services/pro_week/pro_week.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/analytics/analytics_manager.dart';
import 'package:omi/utils/platform/platform_manager.dart';

import '../../helpers/render_shells.dart';
import '../../spine/c7_registry_test.dart' show RecordingAdapter;

const _phone = Size(402, 874);

class _FakeApi extends ProWeekApi {
  GeneratedProWeekResponse? answer = const GeneratedProWeekResponse(state: 'available');
  GeneratedProWeekResponse? onStart;
  int reads = 0;
  final starts = <String>[];

  ApiResult<GeneratedProWeekResponse> _result(GeneratedProWeekResponse? value) =>
      value == null ? const ApiFailure(ApiProblem(ApiProblemKind.transport)) : ApiSuccess(value);

  @override
  Future<ApiResult<GeneratedProWeekResponse>> read() async {
    reads++;
    return _result(answer);
  }

  @override
  Future<ApiResult<GeneratedProWeekResponse>> start(String source) async {
    starts.add(source);
    return _result(onStart);
  }
}

class _Usage extends UsageProvider {
  int freshReads = 0;

  @override
  Future<void> fetchSubscription({bool fresh = false}) async {
    if (fresh) freshReads++;
  }
}

/// With `--dart-define=OMI_RENDER_OUTPUT=<dir>` it writes the PR evidence PNGs.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final line = find.byKey(const Key('pro_week_line'));
  final now = DateTime(2026, 12, 25, 9, 41);
  late RecordingAdapter analytics;
  late _FakeApi api;

  setUpAll(loadFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({'uid': 'render-uid'});
    PackageInfo.setMockInitialValues(
        appName: 'Omi Test', packageName: 'com.omi.test', version: '1.0.0', buildNumber: '1', buildSignature: '');
    await SharedPreferencesUtil.init();
    PlatformManager.initializeForLocalHarness();
    analytics = RecordingAdapter();
    AnalyticsManager.configure(analytics);
    await AnalyticsManager.init();
    api = _FakeApi();
    ProWeekController.instance = ProWeekController(api: api);
  });
  tearDown(AnalyticsManager.resetForTesting);

  GeneratedProWeekResponse running(Duration left, {int seconds = 13200, String state = 'active'}) {
    final ends = now.add(left);
    return GeneratedProWeekResponse(
      state: state,
      startedAt: ends.subtract(ProWeek.length).millisecondsSinceEpoch ~/ 1000,
      endsAt: ends.millisecondsSinceEpoch ~/ 1000,
      transcriptionSeconds: seconds,
    );
  }

  Future<void> assign(String? arm, {String? payload}) async {
    const session = AuthSessionSnapshot(ownerUid: 'render-uid', generation: 1);
    ServerExperiments.instance.debugConfigure(
      keys: const [ProWeekExperiment.enabledFlag],
      session: () => session,
      fetch: (_) async => ApiSuccess([
        if (arm != null)
          GeneratedExperimentAssignment(arm: arm, key: ProWeekExperiment.enabledFlag, payloadJson: payload),
      ]),
    );
    ServerExperiments.instance.refreshIfDue();
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  /// The account on the test arm, with the server's answer about its week already read.
  Future<void> inWeek(WidgetTester tester, GeneratedProWeekResponse answer, {String? payload}) async {
    api.answer = answer;
    await tester.runAsync(() async {
      await assign('test', payload: payload);
      await withClock(Clock.fixed(now), () => ProWeekController.instance.refreshIfDue(force: true));
    });
  }

  Future<void> giftWasOpened() =>
      SharedPreferencesUtil().saveBool('proWeekOpened:available:render-uid', true).then((_) {});

  _Usage usage({PlanType plan = PlanType.basic, bool prices = true, bool sells = true}) {
    final provider = _Usage()
      ..debugSetSubscription(UserSubscriptionResponse(
        subscription: Subscription(plan: plan, status: SubscriptionStatus.active),
        transcriptionSecondsUsed: 0,
        transcriptionSecondsLimit: 18000,
        wordsTranscribedUsed: 0,
        insightsGainedUsed: 0,
        showSubscriptionUi: sells,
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

  Future<void> home(WidgetTester tester, UsageProvider provider, {Brightness brightness = Brightness.light}) =>
      withClock(
        Clock.fixed(now),
        () => pumpHomeShell(tester,
            brightness: brightness,
            viewport: _phone,
            providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)]),
      );

  Future<void> over(
    WidgetTester tester,
    UsageProvider provider,
    void Function(BuildContext context) open, {
    Brightness brightness = Brightness.light,
  }) =>
      withClock(
        Clock.fixed(now),
        () => pumpSheetOnShell(tester, open,
            brightness: brightness,
            viewport: _phone,
            providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)]),
      );

  void openWeek(BuildContext context, {ProWeekCheckout? checkout}) =>
      openProWeek(context, ProWeekController.instance.week!, checkout: checkout);

  Iterable<Map<String, Object>> sent(String name) => analytics.events.where((e) => e.$1 == name).map((e) => e.$2);

  group('the week', () {
    ProWeek? of(GeneratedProWeekResponse response) => ProWeek.from(response, now);

    test('counts the current day and calls the last 24 hours the last day', () {
      expect(of(running(const Duration(days: 7)))!.daysLeft, 7);
      expect(of(running(const Duration(days: 4, hours: 1)))!.daysLeft, 5);
      expect(of(running(const Duration(days: 1, seconds: 1)))!.stage, ProWeekStage.running);
      expect(of(running(const Duration(days: 1, seconds: 1)))!.daysLeft, 2);
      expect(of(running(const Duration(days: 1)))!.stage, ProWeekStage.lastDay);
      expect(of(running(Duration.zero))!.stage, ProWeekStage.ended);
    });

    test('nothing to show for a buyer, a refused account or a state this build does not know', () {
      expect(of(running(const Duration(days: 3), state: 'kept')), isNull);
      expect(of(const GeneratedProWeekResponse(state: 'unavailable')), isNull);
      expect(of(const GeneratedProWeekResponse(state: 'new')), isNull);
    });
  });

  group('the controller', () {
    test('asks only for the test arm', () async {
      for (final arm in ['control', null, 'unknown']) {
        await assign(arm);
        await ProWeekController.instance.refreshIfDue(force: true);
      }
      expect(api.reads, 0);
      await assign('test');
      await ProWeekController.instance.refreshIfDue();
      await ProWeekController.instance.refreshIfDue();
      expect(api.reads, 1);
      expect(ProWeekController.instance.available, isTrue);
    });

    test('a running week stays after the test is switched off', () async {
      await assign('test');
      final left = DateTime.now().add(const Duration(days: 3)).difference(now);
      api.answer = running(left);
      await ProWeekController.instance.refreshIfDue();
      await assign(null);
      expect(ProWeekController.instance.week?.stage, ProWeekStage.running);
    });

    test('a failed read keeps the last answer and another account never sees it', () async {
      await assign('test');
      await ProWeekController.instance.refreshIfDue();
      api.answer = null;
      await ProWeekController.instance.refreshIfDue(force: true);
      expect(ProWeekController.instance.available, isTrue);
      await SharedPreferencesUtil().saveString('uid', 'other');
      expect(ProWeekController.instance.week, isNull);
    });
  });

  testWidgets('control and accounts outside the test keep today\'s Home', (tester) async {
    await giftWasOpened();
    for (final arm in ['control', null]) {
      await tester.runAsync(() => assign(arm));
      await home(tester, usage());
      expect(line, findsNothing, reason: '$arm');
    }
    expect(api.reads, 0);
  });

  for (final brightness in Brightness.values) {
    final theme = brightness.name;
    for (final (slug, left, plan, texts) in [
      ('02-home-in-the-week', const Duration(days: 4, hours: 8), PlanType.unlimitedV2, ['5 days of Pro left']),
      ('04-home-last-day', const Duration(hours: 20), PlanType.unlimitedV2, ['Last day of Pro', 'See Your Week']),
      ('06-home-back-on-free', const Duration(hours: -5), PlanType.basic, ['Back on Free', 'Get Pro']),
    ]) {
      testWidgets('$slug ($theme)', (tester) async {
        await inWeek(tester, running(left));
        await home(tester, usage(plan: plan), brightness: brightness);
        expect(line, findsOneWidget);
        expect(tester.getSize(line).height, 48);
        for (final text in texts) {
          expect(find.text(text), findsOneWidget);
        }
        await captureRenderFrame(tester, '$slug-$theme');
      });
    }

    testWidgets('01 gift ($theme)', (tester) async {
      await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
      await over(tester, usage(), (context) => showProWeekGift(context, ProWeekGiftSource.appOpen),
          brightness: brightness);
      expect(find.text('A week of Omi Pro.\nNo card needed.'), findsOneWidget);
      expect(find.text('A holiday gift from Omi'), findsOneWidget);
      expect(find.text('On Jan 1 you’re back on Free. Nothing to cancel.'), findsOneWidget);
      await captureRenderFrame(tester, '01-gift-$theme');
    });

    testWidgets('03 week ($theme)', (tester) async {
      await inWeek(tester, running(const Duration(days: 4, hours: 8)));
      await over(tester, usage(plan: PlanType.unlimitedV2), openWeek, brightness: brightness);
      expect(find.text('5 days left. 3h 40m used so far.'), findsOneWidget);
      expect(find.textContaining('269.91/year', findRichText: true), findsOneWidget);
      expect(find.textContaining('Trial'), findsNothing);
      await captureRenderFrame(tester, '03-week-$theme');
    });

    testWidgets('05 last day ($theme)', (tester) async {
      await inWeek(tester, running(const Duration(hours: 20), seconds: 24000));
      await over(tester, usage(plan: PlanType.unlimitedV2), openWeek, brightness: brightness);
      await settleRenderFrames(tester);
      expect(find.text('6h 40m'), findsOneWidget);
      expect(find.text('Tomorrow you’re back to 5 hours a month.'), findsOneWidget);
      await captureRenderFrame(tester, '05-last-day-$theme');
      await tester.tap(find.byKey(const Key('pro_week_go_back')));
      await settleRenderFrames(tester, frames: 12);
      expect(find.byType(ProWeekLastDayPage), findsNothing);
    });

    testWidgets('06b back on Free ($theme)', (tester) async {
      await inWeek(tester, running(const Duration(hours: -5), seconds: 24000));
      await over(tester, usage(), openWeek, brightness: brightness);
      expect(find.text('Your Pro week'), findsOneWidget);
      expect(find.text('5h a month'), findsOneWidget);
      await captureRenderFrame(tester, '06b-back-on-free-$theme');
    });
  }

  testWidgets('07 a week not started shows on Home only after the offer opened once', (tester) async {
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    await home(tester, usage());
    expect(line, findsNothing);
    await giftWasOpened();
    await home(tester, usage());
    ProWeekController.instance.notifyListeners();
    await settleRenderFrames(tester);
    expect(find.text('Your free Pro week'), findsOneWidget);
    await captureRenderFrame(tester, '07-home-not-started-light');
  });

  testWidgets('"Back on Free" leaves Home after its days', (tester) async {
    await inWeek(tester, running(const Duration(days: -7)));
    await home(tester, usage());
    expect(line, findsNothing);
    await inWeek(tester, running(const Duration(days: -7)), payload: '{"after_days": 9}');
    await home(tester, usage());
    expect(line, findsOneWidget);
  });

  testWidgets('a build that sells no plan shows nothing', (tester) async {
    await giftWasOpened();
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    await home(tester, usage(sells: false));
    expect(line, findsNothing);
  });

  testWidgets('Start Free Week starts it, reads the plan again and closes', (tester) async {
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    api.onStart = running(ProWeek.length, seconds: 0);
    final provider = usage();
    bool? started;
    await over(
        tester, provider, (context) async => started = await showProWeekGift(context, ProWeekGiftSource.appOpen));
    await withClock(Clock.fixed(now), () async {
      await tester.tap(find.byKey(const Key('pro_week_start')));
      await settleRenderFrames(tester);
    });
    expect(started, isTrue);
    expect(api.starts, ['app_open']);
    expect(provider.freshReads, 1);
    expect(find.byType(ProWeekGiftSheet), findsNothing);
    expect(sent('Pro Week Shown').single, containsPair('surface', 'app_open'));
    expect(sent('Pro Week Choice').single, containsPair('choice', 'start_week'));
  });

  testWidgets('a week that did not start keeps the sheet and claims nothing', (tester) async {
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    final provider = usage();
    await over(tester, provider, (context) => showProWeekGift(context, ProWeekGiftSource.homeRow));
    for (final answer in [null, const GeneratedProWeekResponse(state: 'unavailable')]) {
      api.onStart = answer;
      await tester.tap(find.byKey(const Key('pro_week_start')));
      await settleRenderFrames(tester);
      expect(find.byType(ProWeekGiftSheet), findsOneWidget);
    }
    expect(provider.freshReads, 0);
    await tester.tap(find.byKey(const Key('pro_week_not_now')));
    await settleRenderFrames(tester);
    expect(sent('Pro Week Choice').single, containsPair('choice', 'dismissed'));
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the app opens the offer and the last day once each', (tester) async {
    late BuildContext page;
    final queue = PromptQueue(contextProvider: () => page);
    Future<void> openOnce() => withClock(Clock.fixed(now), () async {
          ProWeekPrompt.openOnce(page, canShowNow: () => true, queue: queue);
          await settleRenderFrames(tester);
        });

    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    await home(tester, usage());
    page = tester.element(find.byType(ProWeekSlot, skipOffstage: false));
    await openOnce();
    expect(find.byType(ProWeekGiftSheet), findsOneWidget);
    await tester.tap(find.byKey(const Key('pro_week_not_now')));
    await settleRenderFrames(tester);
    await openOnce();
    expect(find.byType(ProWeekGiftSheet), findsNothing);

    await inWeek(tester, running(const Duration(days: 3)));
    await openOnce();
    expect(find.byType(ProWeekSheet), findsNothing);

    await inWeek(tester, running(const Duration(hours: 20)));
    await openOnce();
    expect(find.byType(ProWeekLastDayPage), findsOneWidget);
    await tester.tap(find.byKey(const Key('pro_week_go_back')));
    await settleRenderFrames(tester, frames: 12);
    await openOnce();
    expect(find.byType(ProWeekLastDayPage), findsNothing);
  });

  HomeLockedRow threeWaiting() {
    HeldAudioRecording held(DateTime at, int minutes) =>
        HeldAudioRecording(id: '$at', startedAt: at.millisecondsSinceEpoch ~/ 1000, seconds: minutes * 60);
    return HomeLockedRow(day: DateTime(2026, 12, 25), held: [
      held(DateTime(2026, 12, 9, 17, 15), 38),
      held(DateTime(2026, 12, 14, 9, 4), 52),
      held(DateTime(2026, 12, 12, 13, 30), 44),
    ]);
  }

  testWidgets('10 the offer lists the recordings that wait', (tester) async {
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    final row = threeWaiting();
    await over(
        tester, usage(), (context) => showProWeekGift(context, ProWeekGiftSource.waitingRecording, waiting: row));
    expect(find.text('Unlock all 3 with a free week of Omi Pro'), findsOneWidget);
    expect(find.text('2h 14m, kept safe.'), findsOneWidget);
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    await captureRenderFrame(tester, '10-waiting-recordings-light');
  });

  testWidgets('Unlock on waiting recordings opens the offer instead of the paywall', (tester) async {
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    final row = threeWaiting();
    await pumpRenderApp(tester, Scaffold(body: HomeLockedRowView(row: row)),
        brightness: Brightness.light,
        viewport: _phone,
        providers: [ChangeNotifierProvider<UsageProvider>.value(value: usage())]);
    await tester.tap(find.text('Unlock'));
    await settleRenderFrames(tester);
    expect(find.byType(ProWeekGiftSheet), findsOneWidget);
    expect(sent('Paywall Opened'), isEmpty);
  });

  testWidgets('one waiting recording, and one without a length', (tester) async {
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    final row = HomeLockedRow(
        day: DateTime(2026, 12, 25), held: [HeldAudioRecording(id: 'a', startedAt: 1766000000, seconds: 0)]);
    await over(
        tester, usage(), (context) => showProWeekGift(context, ProWeekGiftSource.waitingRecording, waiting: row));
    expect(find.text('Unlock it with a free week of Omi Pro'), findsOneWidget);
    expect(find.textContaining('0m'), findsNothing);
  });

  testWidgets('12 the card over a phone transcript offers the week, and only then', (tester) async {
    Future<void> pump() => pumpRenderApp(tester,
        const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: Column(children: [ProWeekSpeakersCard()]))),
        brightness: Brightness.light,
        viewport: _phone,
        providers: [ChangeNotifierProvider<UsageProvider>.value(value: usage())]);
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'));
    await pump();
    await captureRenderFrame(tester, '11-phone-transcript-card-light');
    await tester.tap(find.byKey(const Key('pro_week_try_free')));
    await settleRenderFrames(tester);
    expect(find.text('See who said what in your next recording'), findsOneWidget);
    await captureRenderFrame(tester, '12-phone-transcript-light');
    await inWeek(tester, running(const Duration(hours: -5)));
    await pump();
    expect(find.byKey(const Key('pro_week_speakers_card')), findsNothing);
  });

  testWidgets('Keep Omi Pro starts the yearly checkout without a trial; a left one keeps the sheet', (tester) async {
    await inWeek(tester, running(const Duration(days: 4, hours: 8)));
    final started = <PaywallPrice>[];
    var outcome = PaywallCheckoutOutcome.cancelled;
    await over(
        tester,
        usage(plan: PlanType.unlimitedV2),
        (context) => openWeek(context, checkout: (_, price) async {
              started.add(price);
              return outcome;
            }));
    expect(sent('Paywall Opened').single, containsPair('source', 'pro_week'));
    final button = find.byKey(const Key('pro_week_buy'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await settleRenderFrames(tester);
    expect(started.single.priceId, 'price_y');
    expect(find.byType(ProWeekSheet), findsOneWidget);
    outcome = PaywallCheckoutOutcome.purchased;
    await tester.tap(button);
    await settleRenderFrames(tester);
    expect(find.byType(ProWeekSheet), findsNothing);
    expect(sent('Pro Week Choice').single, containsPair('choice', 'checkout'));
  });

  testWidgets('a week without recordings claims no hours', (tester) async {
    await inWeek(tester, running(const Duration(hours: 5), seconds: 0));
    await over(tester, usage(plan: PlanType.unlimitedV2), openWeek);
    expect(find.text('0m'), findsNothing);
    expect(find.text('Later today you’re back to 5 hours a month.'), findsOneWidget);
    await captureRenderFrame(tester, '05-last-day-nothing-recorded');
  });

  testWidgets('holiday line can be turned off', (tester) async {
    await inWeek(tester, const GeneratedProWeekResponse(state: 'available'), payload: '{"holiday": false}');
    await over(tester, usage(), (context) => showProWeekGift(context, ProWeekGiftSource.appOpen));
    expect(find.text('A holiday gift from Omi'), findsNothing);
  });

  testWidgets('large text on a narrow phone does not overflow', (tester) async {
    final provider = usage();
    final row = HomeLockedRow(
        day: DateTime(2026, 12, 25), held: [HeldAudioRecording(id: 'a', startedAt: 1766000000, seconds: 1200)]);
    ProWeek week(Duration left) => ProWeek.from(running(left), now)!;
    for (final child in <Widget>[
      ProWeekLine(week: week(const Duration(days: 4)), onTap: () {}),
      ProWeekLine(week: week(const Duration(hours: 4)), onTap: () {}),
      ProWeekLine(week: ProWeek.from(const GeneratedProWeekResponse(state: 'available'), now)!, onTap: () {}),
      const ProWeekGiftSheet(source: ProWeekGiftSource.appOpen),
      ProWeekGiftSheet(source: ProWeekGiftSource.waitingRecording, waiting: row),
      const ProWeekGiftSheet(source: ProWeekGiftSource.phoneTranscript),
      ProWeekSheet(week: week(const Duration(days: 4)), onStarted: () {}),
      ProWeekEndedSheet(week: week(-const Duration(days: 1)), onStarted: () {}),
      ProWeekLastDayPage(week: week(const Duration(hours: 20)), onStarted: () {}),
    ]) {
      final page = child is ProWeekLastDayPage;
      await pumpRenderApp(
        tester,
        MediaQuery(
          data: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(2.5)),
          child: page ? child : Scaffold(body: Column(children: [Flexible(child: child)])),
        ),
        viewport: const Size(320, 568),
        providers: [ChangeNotifierProvider<UsageProvider>.value(value: provider)],
      );
      expect(tester.takeException(), isNull, reason: '${child.runtimeType}');
    }
  });
}
