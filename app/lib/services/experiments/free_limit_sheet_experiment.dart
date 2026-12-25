// The arm of the free-limit sheet test (product/experiments/free-limit-sheet.md).

import 'package:omi/services/experiments/server_experiments.dart';

/// What a free account sees when its monthly cloud minutes are used up.
///
/// An account joins at that moment ([join]), never when it opens the app. The server assigns the
/// arm and records the exposure. Without a rule in the Omi flag store nobody is enrolled and today's
/// sheet stays.
abstract final class FreeLimitSheetExperiment {
  static const enabledFlag = 'free-limit-sheet';

  static const control = 'control';

  /// The new sheet: Omi Pro, or this phone. The phone still takes over by itself, as in [control].
  static const twoWays = 'two_ways';

  /// The new sheet with Omi Pro only. The phone does not take over by itself: new recordings wait on
  /// the server, as they do under the phone-transcription kill switch. Settings still offers the phone.
  static const proOnly = 'pro_only';

  /// The longest a recording or a sheet waits for the arm.
  static const joinTimeout = Duration(seconds: 2);

  static String get arm =>
      ServerExperiments.instance.arm(enabledFlag, fallback: control, known: const {control, twoWays, proOnly});

  static bool get newSheet => arm != control;
  static bool get offersPhone => arm != proOnly;

  /// Enrols the account, waiting at most [joinTimeout]. Without an answer [arm] stays [control].
  static Future<void> join() async {
    try {
      await ServerExperiments.instance.join(enabledFlag).timeout(joinTimeout, onTimeout: () => false);
    } catch (_) {
      // No arm: today's behaviour.
    }
  }

  /// Whether the phone takes over transcription by itself once the minutes are used up.
  static Future<bool> phoneTakesOver() async {
    await join();
    return offersPhone;
  }
}
