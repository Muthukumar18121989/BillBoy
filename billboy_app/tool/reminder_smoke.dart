// Test-only app, never shipped. CI builds it in release mode to prove that a
// warranty reminder really appears on Android. See scripts/android-reminder-test.sh.
import 'package:billboy/core/errors/failures.dart';
import 'package:billboy/core/services/notification_service.dart';
import 'package:billboy/core/services/reminder_service.dart';
import 'package:billboy/core/utils/either.dart';
import 'package:billboy/domain/entities/bill_entity.dart';
import 'package:billboy/domain/repositories/bill_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OneBill implements BillRepository {
  @override
  Future<Either<Failure, List<BillEntity>>> getExpiringWarranties(
    int days,
  ) async {
    final now = DateTime.now();
    return Right([
      BillEntity(
        id: 'smoke',
        userId: 'smoke',
        productName: 'Smoke Test Phone',
        category: 'Others',
        purchaseDate: now,
        // The 1-day reminder falls at 9 am tomorrow.
        warrantyEndDate: DateTime(now.year, now.month, now.day + 2),
        purchaseAmount: 1,
        warrantyStatus: WarrantyStatus.active,
        createdAt: now,
        updatedAt: now,
      ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final notifications = NotificationService();
  await notifications.initialize();
  final reminders = ReminderService(
    _OneBill(),
    notifications,
    await SharedPreferences.getInstance(),
  );
  // Twice, so the second run has to read and cancel the stored reminder.
  await reminders.sync();
  await reminders.sync();
  debugPrint('REMINDERS_SYNCED');
  runApp(const SizedBox());
}
