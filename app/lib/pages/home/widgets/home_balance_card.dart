// Home's balance of free cloud minutes, between the Home/Tasks tabs and Today. A free account in the
// `home-balance-card` test sees it at every balance, from the full month down to 0.

import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show kMinFlingVelocity, kTouchSlop;
import 'package:flutter/material.dart';

import 'package:clock/clock.dart';
import 'package:provider/provider.dart';

import 'package:omi/backend/preferences.dart';
import 'package:omi/models/home_balance.dart';
import 'package:omi/pages/conversations/home/home_row_render_observer.dart';
import 'package:omi/pages/home/widgets/home_balance_card_layout.dart';
import 'package:omi/pages/home/widgets/home_balance_light.dart';
import 'package:omi/pages/home/widgets/home_balance_sheet.dart';
import 'package:omi/providers/capture_provider.dart';
import 'package:omi/providers/home_provider.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/experiments/home_balance_experiment.dart';
import 'package:omi/services/experiments/server_experiments.dart';
import 'package:omi/ui/ui.dart';
import 'package:omi/utils/analytics/registry/events.g.dart';
import 'package:omi/utils/analytics/registry/typed_events.dart';
import 'package:omi/utils/enums.dart';
import 'package:omi/utils/l10n_extensions.dart';

/// Decides whether the card shows and keeps its number current. Draws nothing for `control`, for an
/// account outside the test and for an account without a monthly balance.
class HomeBalanceSlot extends StatefulWidget {
  const HomeBalanceSlot({super.key});

  /// How often the plan is read again while a recording spends minutes in front of the reader.
  static const refreshEvery = Duration(minutes: 1);

  /// Account and state already counted as shown in this app session.
  static final Set<(String, HomeBalanceState)> _shownThisSession = {};

  /// Accounts whose card has already shrunk since the app came to the front.
  static final Set<String> _shrunkThisOpen = {};

  @visibleForTesting
  static void resetSession() {
    _shownThisSession.clear();
    _shrunkThisOpen.clear();
  }

  @override
  State<HomeBalanceSlot> createState() => _HomeBalanceSlotState();
}

class _HomeBalanceSlotState extends State<HomeBalanceSlot> with WidgetsBindingObserver {
  Timer? _refresh;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _watch();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // No timer while the app is away; the provider reads the plan again on return.
    if (state == AppLifecycleState.resumed) {
      _watch();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _refresh?.cancel();
      _refresh = null;
    }
  }

  void _watch() {
    _refresh ??= Timer.periodic(HomeBalanceSlot.refreshEvery, (_) => _refreshIfSpending());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refresh?.cancel();
    super.dispose();
  }

  bool get _inFront {
    if (!mounted || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return false;
    final home = context.read<HomeProvider?>();
    return (home == null || home.selectedIndex == HomeProvider.homeTab) && ModalRoute.of(context)?.isCurrent != false;
  }

  void _refreshIfSpending() {
    if (!_inFront || !HomeBalanceExperiment.showsCard) return;
    final usage = context.read<UsageProvider?>();
    final recording = switch (context.read<CaptureProvider?>()?.recordingState) {
      RecordingState.record || RecordingState.deviceRecord => true,
      _ => false,
    };
    final spending = recording && (HomeBalance.of(usage)?.minutesLeft ?? 0) > 0;
    if (spending || HomeBalance.monthEnded(usage)) unawaited(usage?.fetchSubscription(fresh: true));
  }

  void _countShown(HomeBalanceState state, HomeBalance balance) {
    if (!_inFront || !HomeBalanceSlot._shownThisSession.add((SharedPreferencesUtil().uid, state))) return;
    const TypedEvents().emit(PlanBalanceCardShown(
      state: PlanBalanceCardShownState.values.byName(state.name),
      remainingMinutes: balance.minutesLeft,
    ));
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      await showHomeBalanceSheet(context);
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: ServerExperiments.instance.listenable,
        builder: (context, _, __) {
          if (!HomeBalanceExperiment.showsCard) return const SizedBox.shrink();
          final balance = context.select<UsageProvider?, HomeBalance?>(HomeBalance.of);
          if (balance == null) return const SizedBox.shrink();
          final state = balance.state(HomeBalanceExperiment.lowMinutes);
          return HomeRowRenderObserver(
            shouldObserve: () => _inFront,
            onComposited: () => _countShown(state, balance),
            child: _ShrinkingCard(
              key: ValueKey(SharedPreferencesUtil().uid),
              balance: balance,
              state: state,
              onTap: _open,
              seen: () => _inFront,
            ),
          );
        },
      );
}

/// The card opens full, then shrinks to a thin bar with the minutes left, which it stays until the app
/// comes to the front again. A swipe up or sideways shrinks it at once.
class _ShrinkingCard extends StatefulWidget {
  const _ShrinkingCard(
      {super.key, required this.balance, required this.state, required this.onTap, required this.seen});

  final HomeBalance balance;
  final HomeBalanceState state;
  final VoidCallback onTap;

  /// Whether the reader has Home in front of them.
  final bool Function() seen;

  @override
  State<_ShrinkingCard> createState() => _ShrinkingCardState();
}

class _ShrinkingCardState extends State<_ShrinkingCard> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _duration = Duration(milliseconds: 550);
  static const _curve = Cubic(0.32, 0.72, 0, 1);

  late final AnimationController _expansion = AnimationController(vsync: this, value: _startsFull() ? 1 : 0);
  Timer? _hold;
  bool _wasAway = false;

  String get _uid => SharedPreferencesUtil().uid;
  String get _fullAtKey => 'homeBalanceFullAt:$_uid';

  bool _startsFull() {
    if (HomeBalanceExperiment.fullSeconds <= 0 || HomeBalanceSlot._shrunkThisOpen.contains(_uid)) return false;
    final last = DateTime.tryParse(SharedPreferencesUtil().getString(_fullAtKey));
    return last == null || clock.now().difference(last).inMinutes.abs() >= HomeBalanceExperiment.fullEveryMinutes;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _hold?.cancel();
      _wasAway = true;
    } else if (state == AppLifecycleState.resumed && _wasAway) {
      _wasAway = false;
      HomeBalanceSlot._shrunkThisOpen.remove(_uid);
      // Growing above rows the reader has scrolled to would move them.
      final scrolled = (Scrollable.maybeOf(context)?.position.pixels ?? 0) > 0;
      if (!scrolled && _startsFull()) _expansion.value = 1;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hold?.cancel();
    _expansion.dispose();
    super.dispose();
  }

  /// The hold counts from when the card is on screen, not from when it was built.
  void _startHold() {
    if (_expansion.value < 1 || _expansion.isAnimating || (_hold?.isActive ?? false) || !widget.seen()) return;
    if (HomeBalanceExperiment.fullEveryMinutes > 0) {
      unawaited(SharedPreferencesUtil().saveString(_fullAtKey, clock.now().toIso8601String()));
    }
    _hold = Timer(Duration(seconds: HomeBalanceExperiment.fullSeconds), _shrinkAtTop);
  }

  /// Shrinking above rows the reader has scrolled to would move them under the finger, so it waits.
  void _shrinkAtTop() {
    if (!mounted) return;
    final list = Scrollable.maybeOf(context)?.position;
    if (list != null && (list.pixels > 0 || list.isScrollingNotifier.value)) {
      _hold = Timer(const Duration(seconds: 1), _shrinkAtTop);
      return;
    }
    _shrink();
  }

  void _shrink() {
    _hold?.cancel();
    HomeBalanceSlot._shrunkThisOpen.add(_uid);
    _settle(0);
  }

  void _settle(double to) => unawaited(_expansion
      .animateTo(to,
          duration: OmiMotion.of(context).standard == Duration.zero ? Duration.zero : _duration, curve: _curve)
      .orCancel
      .catchError((Object _) {}, test: (error) => error is TickerCanceled));

  void _dragStart(DragStartDetails _) {
    _hold?.cancel();
    _expansion.stop();
    _dragged = 0;
  }

  double _dragged = 0;

  /// Follows a finger up the card without taking the scroll from the list under it.
  double _up = 0;

  void _pointerMove(PointerMoveEvent event) {
    _up -= event.delta.dy;
    if (_up > kTouchSlop && !_expansion.isAnimating && _expansion.value == 1) _shrink();
  }

  void _dragUpdate(DragUpdateDetails details) {
    _dragged += details.primaryDelta ?? 0;
    _expansion.value = 1 - (_dragged.abs() / (context.size?.width ?? 1) * 1.5).clamp(0, 1);
  }

  void _dragEnd(DragEndDetails details) {
    if (_expansion.value < 0.7 || (details.primaryVelocity ?? 0).abs() > kMinFlingVelocity * 4) {
      _shrink();
    } else {
      _settle(1);
    }
  }

  @override
  Widget build(BuildContext context) => HomeRowRenderObserver(
        shouldObserve: widget.seen,
        onComposited: _startHold,
        child: AnimatedBuilder(
          animation: _expansion,
          builder: (context, _) {
            final thin = _expansion.value == 0;
            return Listener(
                onPointerDown: (_) => _up = 0,
                onPointerMove: thin ? null : _pointerMove,
                child: GestureDetector(
                  onHorizontalDragStart: thin ? null : _dragStart,
                  onHorizontalDragUpdate: thin ? null : _dragUpdate,
                  onHorizontalDragEnd: thin ? null : _dragEnd,
                  onHorizontalDragCancel: thin ? null : () => _settle(1),
                  child: HomeBalanceCard(
                    balance: widget.balance,
                    state: widget.state,
                    expansion: _expansion.value,
                    onTap: widget.onTap,
                    onDismiss: thin ? null : _shrink,
                  ),
                ));
          },
        ),
      );
}

/// The card itself. Full: the minutes left and Upgrade, the bar, "Free plan" and when they reset. Thin:
/// the minutes left and the bar. The light behind them dims as the minutes go and is out at 0. The whole
/// card is one button in both forms.
class HomeBalanceCard extends StatelessWidget {
  const HomeBalanceCard({
    super.key,
    required this.balance,
    required this.state,
    required this.onTap,
    this.expansion = 1,
    this.onDismiss,
  });

  final HomeBalance balance;
  final HomeBalanceState state;
  final VoidCallback onTap;

  /// 1 is the full card, 0 the thin one.
  final double expansion;
  final VoidCallback? onDismiss;

  /// The thin card's height at the default text size, and the least a finger needs.
  static const thinHeight = 44.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final left = l10n.homeBalanceMinutesLeft(balance.minutesLeft);
    final plan = balance.onBasic ? l10n.homeBalanceOnBasic : l10n.homeBalanceFreePlan;
    final resets = l10n.freeMinutesResets(OmiDateFormat.of(context).monthDay(balance.resetsAt));
    final detail = OmiType.footnote.copyWith(color: OmiLit.textSecondary, height: 18 / 13);
    final usedUp = state == HomeBalanceState.usedUp;
    // What only the full card has fades out early. It keeps its place until the card is thin, so the height
    // never jumps.
    final extras = const Interval(0.55, 1).transform(expansion);
    return Padding(
      padding: const EdgeInsets.fromLTRB(OmiSpacing.md, 6, OmiSpacing.md, OmiSpacing.xxs),
      child: Semantics(
        button: true,
        label: '$left, $plan, $resets, ${l10n.upgrade}',
        excludeSemantics: true,
        onTap: onTap,
        onDismiss: onDismiss,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: OmiRadius.xlAll,
            boxShadow: [
              if (!usedUp) const BoxShadow(color: OmiLit.shadow, blurRadius: 20, offset: Offset(0, 8)),
            ],
          ),
          child: Material(
            key: const Key('home_balance_card'),
            color: usedUp ? OmiLit.unlit : OmiLit.surface,
            borderRadius: OmiRadius.xlAll,
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(
                gradient: homeBalanceLight(
                  usedUp ? 0 : 0.45 + 0.55 * balance.fractionLeft,
                  reach: const Size(1.2, 1.9),
                ),
              ),
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: thinHeight),
                  child: Padding(
                    padding: EdgeInsetsDirectional.lerp(
                      const EdgeInsetsDirectional.symmetric(horizontal: 18, vertical: 12),
                      const EdgeInsetsDirectional.fromSTEB(18, 14, 14, 14),
                      expansion,
                    )!,
                    child: HomeBalanceCardLayout(
                      expansion: expansion,
                      minutes: _MinutesLeft(balance: balance, state: state, expansion: expansion),
                      bar: HomeBalanceLitBar(fraction: balance.fractionLeft, low: state == HomeBalanceState.low),
                      upgrade: expansion == 0 ? null : Opacity(opacity: extras, child: const _UpgradePill()),
                      detail: expansion == 0
                          ? null
                          : Opacity(
                              opacity: extras,
                              child: _Ends(start: Text(plan, style: detail), end: Text(resets, style: detail)),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "190 min left", wherever the language puts the number, which is large on the full card.
class _MinutesLeft extends StatelessWidget {
  const _MinutesLeft({required this.balance, required this.state, required this.expansion});

  final HomeBalance balance;
  final HomeBalanceState state;
  final double expansion;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      HomeBalanceState.available => OmiPalette.dark.textPrimary,
      HomeBalanceState.low => OmiLit.warningText,
      HomeBalanceState.usedUp => OmiLit.limitText,
    };
    final number = '${balance.minutesLeft}';
    final text = context.l10n.homeBalanceMinutesLeft(balance.minutesLeft);
    final at = text.indexOf(number);
    final words = OmiType.callout.copyWith(color: color, fontWeight: FontWeight.w600, wordSpacing: 2 * expansion);
    final full = OmiType.title1;
    final large = full.copyWith(
      color: color,
      height: 1,
      fontSize: lerpDouble(words.fontSize, full.fontSize, expansion),
      letterSpacing: -0.4 * expansion,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Text.rich(
      key: const Key('home_balance_left'),
      TextSpan(
        style: words,
        children: at < 0
            ? [TextSpan(text: text)]
            : [
                TextSpan(text: text.substring(0, at)),
                TextSpan(text: number, style: large),
                TextSpan(text: text.substring(at + number.length)),
              ],
      ),
    );
  }
}

/// Looks like a button; the card around it takes the tap.
class _UpgradePill extends StatelessWidget {
  const _UpgradePill();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: OmiPalette.dark.accent, borderRadius: OmiRadius.pillAll),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Align(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                context.l10n.upgrade,
                style: OmiType.subhead.copyWith(color: OmiPalette.dark.onAccent, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      );
}

/// Two texts at the ends of a line; the second drops below when they do not fit side by side.
class _Ends extends StatelessWidget {
  const _Ends({required this.start, required this.end});

  final Widget start;
  final Widget end;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: OmiSpacing.sm,
        children: [start, end],
      );
}

/// The sheet's bar: the minutes left as a share of the month. It shrinks; at 0 only the track is left.
class HomeBalanceBar extends StatelessWidget {
  const HomeBalanceBar({super.key, required this.balance, required this.state});

  final HomeBalance balance;
  final HomeBalanceState state;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: LinearProgressIndicator(
          value: balance.fractionLeft,
          minHeight: 6,
          borderRadius: OmiRadius.pillAll,
          color: homeBalanceColor(state),
          backgroundColor: OmiColors.surface3,
        ),
      );
}

Color homeBalanceColor(HomeBalanceState state) => switch (state) {
      HomeBalanceState.available => OmiColors.textPrimary,
      HomeBalanceState.low => OmiColors.warning,
      HomeBalanceState.usedUp => OmiColors.dangerMuted,
    };
