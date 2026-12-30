import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/bill_entity.dart';
import '../../domain/repositories/bill_repository.dart';
import '../constants/app_constants.dart';
import 'notification_service.dart';

/// Keeps this phone's scheduled warranty reminders in step with the user's
/// bills. Every sync replaces the whole set, so edits, deletions, a reinstall
/// or a bill added on another phone need no special handling.
class ReminderService {
  final BillRepository _bills;
  final NotificationService _notifications;
  final SharedPreferences _prefs;

  /// iOS keeps at most 64 pending notifications, so schedule the soonest ones.
  /// Later ones are picked up the next time the app opens.
  static const maxScheduled = 60;
  static const _reminderHour = 9;
  static const _enabledKey = 'warranty_reminders_enabled';

  Future<void> _queue = Future.value();

  ReminderService(this._bills, this._notifications, this._prefs);

  bool get isEnabled => _prefs.getBool(_enabledKey) ?? true;

  Future<void> setEnabled(bool enabled) async {
    await _prefs.setBool(_enabledKey, enabled);
    if (enabled) await requestPermission();
    await sync();
  }

  Future<void> requestPermission() async {
    if (!isEnabled) return;
    try {
      await _notifications.requestPermission();
    } catch (e) {
      debugPrint('ReminderService: permission request failed: $e');
    }
  }

  /// Reschedules every reminder. Never throws: a reminder problem must not
  /// break saving a bill.
  Future<void> sync() => _enqueue(() async {
        if (!isEnabled) return _notifications.cancelScheduled();

        final result = await _bills.getExpiringWarranties(365 * 100);
        // Offline or signed out: keep the reminders that are already set.
        if (result.isLeft) return;

        await _notifications.cancelScheduled();
        for (final reminder in upcoming(result.right, DateTime.now())) {
          await _notifications.schedule(reminder);
        }
      });

  /// Removes all reminders, so the next person on this phone sees none.
  Future<void> clear() => _enqueue(_notifications.cancelScheduled);

  /// Runs one job at a time. Overlapping syncs could restore a reminder that
  /// was just removed.
  Future<void> _enqueue(Future<void> Function() job) {
    return _queue = _queue.then((_) => job()).catchError(
          (Object e) => debugPrint('ReminderService failed: $e'),
        );
  }

  @visibleForTesting
  static List<WarrantyReminder> upcoming(
    List<BillEntity> bills,
    DateTime now,
  ) {
    final reminders = <WarrantyReminder>[];
    for (final bill in bills) {
      final end = bill.warrantyEndDate;
      if (end == null) continue;
      for (final days in AppConstants.warrantyReminderDays) {
        final at = DateTime(end.year, end.month, end.day - days, _reminderHour);
        if (!at.isAfter(now)) continue;
        reminders.add(WarrantyReminder(
          id: '${bill.id}/$days'.hashCode & 0x7fffffff,
          productName: bill.productName,
          daysLeft: days,
          at: at,
        ));
      }
    }
    reminders.sort((a, b) => a.at.compareTo(b.at));
    return reminders.take(maxScheduled).toList();
  }
}
