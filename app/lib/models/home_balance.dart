// This month's free cloud minutes as Home's balance card and its sheet state them: how many are left,
// when they reset, and which accounts have no balance to state.

import 'package:flutter/foundation.dart';

import 'package:clock/clock.dart';

import 'package:omi/backend/preferences.dart';
import 'package:omi/providers/usage_provider.dart';
import 'package:omi/services/capture/free_tier_on_device_stt_flag.dart';
import 'package:omi/services/capture/phone_transcription_choice.dart';
import 'package:omi/services/experiments/free_tier_on_device_stt_gate.dart';

enum HomeBalanceState { available, low, usedUp }

/// What a free account has left of this month's free cloud minutes, as the server last said it.
@immutable
class HomeBalance {
  const HomeBalance({
    required this.minutesLeft,
    required this.limitMinutes,
    required this.resetsAt,
    this.onBasic = false,
  });

  /// Rounded up, so it reads 0 only when nothing is left.
  final int minutesLeft;
  final int limitMinutes;

  /// The first instant of the next usage month, on this phone's clock.
  final DateTime resetsAt;

  /// The minutes are used up and this phone transcribes instead.
  final bool onBasic;

  double get fractionLeft => minutesLeft / limitMinutes;

  HomeBalanceState state(int lowMinutes) => minutesLeft == 0
      ? HomeBalanceState.usedUp
      : minutesLeft <= lowMinutes
          ? HomeBalanceState.low
          : HomeBalanceState.available;

  /// Usage months are UTC calendar months.
  static DateTime _nextMonth(DateTime at) {
    final utc = at.toUtc();
    return DateTime.utc(utc.year, utc.month + 1);
  }

  /// The plan on hand was read in a month that has since ended: its minutes are last month's.
  static bool monthEnded(UsageProvider? usage) {
    final readAt = usage?.subscriptionReadAt;
    return readAt != null && !clock.now().toUtc().isBefore(_nextMonth(readAt));
  }

  /// Null when there is no monthly balance to state: a paid or unread plan, an open billing problem,
  /// unlimited cloud from a first pairing or a credit, or a plan without monthly cloud minutes.
  static HomeBalance? of(UsageProvider? usage) {
    final response = usage?.subscription;
    if (usage == null || response == null || !usage.showSubscriptionUI || monthEnded(usage)) return null;
    final plan = response.subscription.plan;
    if (plan.isPaid || plan.isUnknown || response.paymentIssue != null) return null;
    if (!response.hasMonthlyCloudMinutes || response.openPairingCloudWindowEndsAt != null) return null;
    final limit = response.transcriptionSecondsLimit;
    final allowance = response.transcriptionAllowance;
    if (limit < 60 || allowance == null) return null;
    final int secondsLeft;
    if (allowance.isManaged && allowance.reason == 'plan_within_allowance') {
      secondsLeft = allowance.remainingSeconds ?? limit - response.transcriptionSecondsUsed;
    } else if (allowance.isOnDevice && allowance.reason == 'plan_allowance_exhausted') {
      secondsLeft = 0;
    } else {
      return null;
    }
    final minutesLeft = (secondsLeft.clamp(0, limit) / 60).ceil();
    return HomeBalance(
      minutesLeft: minutesLeft,
      limitMinutes: (limit / 60).ceil(),
      resetsAt: _nextMonth(clock.now()).toLocal(),
      onBasic: minutesLeft == 0 && _phoneTranscribes,
    );
  }

  static bool get _phoneOffered => FreeTierOnDeviceSttFlag.isEnabled() && !FreeTierOnDeviceSttGate.lastKnownKilled;

  static bool get _phoneTranscribes => PhoneTranscriptionChoice.isPinned(SharedPreferencesUtil()) && _phoneOffered;

  /// This phone takes over at 0 minutes: the switch is on and the reader set up no provider of their own.
  static bool get phoneTakesOver =>
      _phoneOffered && (!SharedPreferencesUtil().customSttConfig.isEnabled || _phoneTranscribes);

  @override
  bool operator ==(Object other) =>
      other is HomeBalance &&
      other.minutesLeft == minutesLeft &&
      other.limitMinutes == limitMinutes &&
      other.resetsAt == resetsAt &&
      other.onBasic == onBasic;

  @override
  int get hashCode => Object.hash(minutesLeft, limitMinutes, resetsAt, onBasic);
}
