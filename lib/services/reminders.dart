import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Local notifications: daily reminders and workout cues.
class Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();

  static const waterHours = [10, 12, 14, 16, 18, 20];
  static const _walkId = 1;
  static const _recapId = 2;

  /// What the user opened the app from: [recap], or null.
  final opened = ValueNotifier<String?>(null);
  static const recap = 'recap';
  static const _waterId = 100;
  static const _cueId = 50;

  static const _reminder = NotificationDetails(
    android: AndroidNotificationDetails('reminders', 'Reminders'),
    iOS: DarwinNotificationDetails(),
  );
  static const _cue = NotificationDetails(
    android: AndroidNotificationDetails(
      'workout_cues',
      'Workout cues',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(
      interruptionLevel: InterruptionLevel.timeSensitive,
    ),
  );

  Future<void> init() async {
    await _plugin.initialize(
      onDidReceiveNotificationResponse: (r) => opened.value = r.payload,
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_steps'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      opened.value = launch!.notificationResponse?.payload;
    }
  }

  Future<bool> requestPermission() async =>
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission() ??
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true) ??
      false;

  Future<void> cue(String title, String body) => _plugin.show(
    id: _cueId,
    title: title,
    body: body,
    notificationDetails: _cue,
  );

  /// Sets the daily reminders. Called at every launch, which also corrects the
  /// times after the clocks change or the phone moves to another time zone.
  Future<void> schedule({
    required int? walkAt,
    required bool water,
    required bool recap,
    required DateTime now,
  }) async {
    await _plugin.cancel(id: _walkId);
    if (walkAt != null) {
      await _daily(
        _walkId,
        walkAt,
        now,
        'Time for a walk',
        'A few minutes is enough to start.',
      );
    }
    await _plugin.cancel(id: _recapId);
    if (recap) {
      final sunday = DateTime(
        now.year,
        now.month,
        now.day + 7 - now.weekday,
        18,
      );
      await _repeat(
        _recapId,
        sunday.isAfter(now)
            ? sunday
            : DateTime(now.year, now.month, now.day + 7, 18),
        'Your week in steps',
        'Your recap is ready.',
        DateTimeComponents.dayOfWeekAndTime,
        payload: Reminders.recap,
      );
    }
    for (final (i, h) in waterHours.indexed) {
      await _plugin.cancel(id: _waterId + i);
      if (water) {
        await _daily(
          _waterId + i,
          h * 60,
          now,
          'Drink some water',
          'Tap to log a glass.',
        );
      }
    }
  }

  Future<void> _daily(
    int id,
    int minutes,
    DateTime now,
    String title,
    String body,
  ) {
    var at = DateTime(now.year, now.month, now.day, 0, minutes);
    if (!at.isAfter(now)) {
      at = DateTime(now.year, now.month, now.day + 1, 0, minutes);
    }
    return _repeat(id, at, title, body, DateTimeComponents.time);
  }

  Future<void> _repeat(
    int id,
    DateTime at,
    String title,
    String body,
    DateTimeComponents every, {
    String? payload,
  }) => _plugin.zonedSchedule(
    id: id,
    title: title,
    body: body,
    scheduledDate: tz.TZDateTime.from(at, tz.UTC),
    notificationDetails: _reminder,
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    matchDateTimeComponents: every,
    payload: payload,
  );

  Future<void> cancelAll() => _plugin.cancelAll();
}
