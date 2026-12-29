import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Local notifications: daily reminders and workout cues.
class Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();

  static const waterHours = [10, 12, 14, 16, 18, 20];
  static const _walkId = 1;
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

  Future<void> init() => _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_steps'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );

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
    return _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      notificationDetails: _reminder,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> cancelAll() => _plugin.cancelAll();
}
