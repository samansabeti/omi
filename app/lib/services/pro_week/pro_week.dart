import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:clock/clock.dart';

import 'package:omi/backend/http/api/pro_week.dart';
import 'package:omi/backend/http/api_result.dart';
import 'package:omi/backend/preferences.dart';
import 'package:omi/backend/schema/gen/pro_week_wire.g.dart' show GeneratedProWeekResponse;
import 'package:omi/services/experiments/pro_week_experiment.dart';

/// Where an account stands with its one free Pro week.
enum ProWeekStage {
  /// It can start one.
  available,

  /// More than a day is left.
  running,

  /// The last 24 hours.
  lastDay,

  /// Over, and the account is back on Free.
  ended,
}

@immutable
class ProWeek {
  const ProWeek._({required this.stage, this.endsAt, this.used = Duration.zero, this.daysLeft = 0});

  static const length = Duration(days: 7);
  static const totalDays = 7;

  final ProWeekStage stage;

  /// Null only while [ProWeekStage.available].
  final DateTime? endsAt;

  /// Cloud transcription in the week so far.
  final Duration used;

  /// Days left, the current one included.
  final int daysLeft;

  /// Null when the app has nothing to say: no week to offer, or the reader bought Omi Pro.
  static ProWeek? from(GeneratedProWeekResponse response, DateTime now) {
    if (response.state == 'available') return const ProWeek._(stage: ProWeekStage.available);
    final ends = response.endsAt;
    if (ends == null || (response.state != 'active' && response.state != 'ended')) return null;
    final endsAt = DateTime.fromMillisecondsSinceEpoch(ends * 1000);
    final left = endsAt.difference(now);
    return ProWeek._(
      stage: left <= Duration.zero
          ? ProWeekStage.ended
          : left <= const Duration(days: 1)
              ? ProWeekStage.lastDay
              : ProWeekStage.running,
      endsAt: endsAt,
      used: Duration(seconds: response.transcriptionSeconds ?? 0),
      daysLeft: left <= Duration.zero ? 0 : (left.inSeconds / Duration.secondsPerDay).ceil().clamp(1, totalDays),
    );
  }
}

/// The signed-in account's free Pro week. It asks the server only for an account on the test arm, or
/// one that started its week on this phone: a running week is shown to its end even after the test is
/// switched off.
class ProWeekController extends ChangeNotifier {
  ProWeekController({ProWeekApi api = const ProWeekApi()}) : _api = api;

  static ProWeekController instance = ProWeekController();

  static const refreshEvery = Duration(minutes: 15);

  final ProWeekApi _api;
  GeneratedProWeekResponse? _response;
  String? _owner;
  DateTime? _askedAt;
  bool _starting = false;

  String get _uid => SharedPreferencesUtil().uid;
  static String _startedKey(String uid) => 'proWeekStarted:$uid';

  bool get _applies =>
      _uid.isNotEmpty && (ProWeekExperiment.inTest || SharedPreferencesUtil().getBool(_startedKey(_uid)));

  /// What to show now; null for everybody else.
  ProWeek? get week {
    final response = _response;
    if (response == null || _owner != _uid || !_applies) return null;
    return ProWeek.from(response, clock.now());
  }

  bool get available => week?.stage == ProWeekStage.available;

  /// Reads the week when it applies and was not read within [refreshEvery].
  Future<void> refreshIfDue({bool force = false}) async {
    final uid = _uid;
    if (_owner != uid) {
      _owner = uid;
      _response = null;
      _askedAt = null;
    }
    if (!_applies || _starting) return;
    final now = clock.now();
    final asked = _askedAt;
    if (!force && asked != null && now.difference(asked) < refreshEvery) return;
    _askedAt = now;
    final result = await _api.read();
    if (!_starting) _take(uid, result);
  }

  /// Starts the week; false when it did not start, and then nothing was given.
  Future<bool> start(String source) async {
    final uid = _uid;
    if (_starting || _owner != uid) return false;
    _starting = true;
    try {
      _take(uid, await _api.start(source));
    } finally {
      _starting = false;
    }
    final stage = _owner == uid ? week?.stage : null;
    return stage == ProWeekStage.running || stage == ProWeekStage.lastDay;
  }

  /// A failed read keeps the last answer; another account's answer is dropped.
  void _take(String uid, ApiResult<GeneratedProWeekResponse> result) {
    if (_owner != uid || uid != _uid) return;
    if (result case ApiSuccess(:final data)) {
      _response = data;
      if (data.startedAt != null) unawaited(SharedPreferencesUtil().saveBool(_startedKey(uid), true));
      notifyListeners();
    }
  }
}
