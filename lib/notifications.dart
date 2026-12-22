import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';

/// Lesson reminders as real notifications, so a lesson announces itself even
/// when the app is closed. Everything runs on the phone: no Firebase and no
/// Google services, which is what a Huawei phone can do.
class Reminders {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _asked = false;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> init() async {
    if (_ready || !supported) return;
    try {
      tzdata.initializeTimeZones();
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (e) {
      debugPrint('REMINDER TIMEZONE FAILED: $e');
    }
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    try {
      await _plugin.initialize(const InitializationSettings(android: android, iOS: ios));
      _ready = true;
    } catch (e) {
      // A phone that refuses the notification plugin (some Huawei builds do)
      // must never break a page: reminders simply stay in-app.
      debugPrint('REMINDER PLUGIN FAILED: $e');
      return;
    }
  }

  /// Asks for the two permissions a reminder that lands on time needs: posting
  /// notifications, and exact alarms. Called once, the first time a reminder is
  /// set. Safe to call again; the phone simply answers.
  static Future<void> askPermission() async {
    if (!supported) return;
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    await android.requestNotificationsPermission();
    if (!_asked) {
      _asked = true;
      await android.requestExactAlarmsPermission();
    }
  }

  /// Schedules one lesson's reminder. A session with its own date fires that
  /// day; a weekly session fires the next time its weekday comes round.
  static Future<void> schedule(StudySession s, {String? termName}) async {
    if (!supported) return;
    await init();
    await _plugin.cancel(s.id);
    if (s.remindMinutes <= 0) return;
    final when = _fireTime(s);
    if (when == null || !when.isAfter(DateTime.now())) return;
    final title = s.topic.trim().isEmpty ? 'Lesson' : s.topic.trim();
    final parts = [
      '${s.start}-${s.end}',
      if ((s.place ?? '').trim().isNotEmpty) s.place!.trim(),
      if ((termName ?? '').trim().isNotEmpty) termName!.trim(),
    ];
    await _plugin.zonedSchedule(
      s.id,
      title,
      parts.join(' · '),
      tz.TZDateTime.from(when, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'medq_lessons',
          'Lesson reminders',
          channelDescription: 'Reminders for the lessons in the teaching schedule',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
        ),
      ),
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: 'session:${s.id}',
    );
  }

  static Future<void> cancel(int sessionId) async {
    if (!supported) return;
    await init();
    await _plugin.cancel(sessionId);
  }

  /// Rebuilds every reminder from the schedule as it stands now: deleted
  /// sessions lose theirs, edited ones move, new ones appear.
  static Future<void> resync(List<StudySession> sessions, {String? termName}) async {
    if (!supported) return;
    await init();
    await _plugin.cancelAll();
    for (final s in sessions) {
      await schedule(s, termName: termName);
    }
  }

  static DateTime? _fireTime(StudySession s) {
    final own = s.date == null ? null : DateTime.tryParse(s.date!);
    final day = own ?? _nextWeekday(s.weekday);
    final bits = s.start.split(':');
    final h = int.tryParse(bits.first) ?? 9;
    final m = bits.length > 1 ? int.tryParse(bits[1]) ?? 0 : 0;
    final at = DateTime(day.year, day.month, day.day, h, m).subtract(Duration(minutes: s.remindMinutes));
    if (own != null) return at;
    // A weekly lesson: if this week's moment has already gone, the next one.
    return at.isAfter(DateTime.now()) ? at : at.add(const Duration(days: 7));
  }

  static DateTime _nextWeekday(int weekday) {
    final now = DateTime.now();
    var d = DateTime(now.year, now.month, now.day);
    var guard = 0;
    while (d.weekday != weekday && guard < 8) {
      d = d.add(const Duration(days: 1));
      guard++;
    }
    return d;
  }
}
