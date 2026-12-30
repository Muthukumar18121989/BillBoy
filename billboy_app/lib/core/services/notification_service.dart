import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;

class WarrantyReminder {
  final int id;
  final String productName;
  final int daysLeft;
  final DateTime at;

  const WarrantyReminder({
    required this.id,
    required this.productName,
    required this.daysLeft,
    required this.at,
  });
}

class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'warranty_channel',
      'Warranty Reminders',
      channelDescription: 'Tells you before a warranty ends',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  Future<void> initialize() async {
    tz.initializeTimeZones();

    await _plugin.initialize(
      const InitializationSettings(
        // Kept in release builds by res/raw/keep.xml.
        android: AndroidInitializationSettings('ic_notification'),
        // Ask when the first reminder is set, not at launch.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  Future<void> schedule(WarrantyReminder reminder) {
    final days = reminder.daysLeft;
    return _plugin.zonedSchedule(
      reminder.id,
      'Warranty ending soon',
      'Your ${reminder.productName} warranty ends in '
          '$days day${days == 1 ? '' : 's'}.',
      tz.TZDateTime.from(reminder.at, tz.local),
      _details,
      // Exact alarms need a special permission that Google Play restricts.
      // Android may deliver these a little after the chosen time.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Cancels reminders that have not fired. Ones already shown stay visible.
  Future<void> cancelScheduled() async {
    for (final request in await _plugin.pendingNotificationRequests()) {
      await _plugin.cancel(request.id);
    }
  }
}
