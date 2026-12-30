import 'package:billboy/core/errors/failures.dart';
import 'package:billboy/core/services/notification_service.dart';
import 'package:billboy/core/services/reminder_service.dart';
import 'package:billboy/core/utils/either.dart';
import 'package:billboy/domain/entities/bill_entity.dart';
import 'package:billboy/domain/repositories/bill_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Bills extends Mock implements BillRepository {}

class _Notifications extends Mock implements NotificationService {}

BillEntity _bill(String id, DateTime? end) => BillEntity(
      id: id,
      userId: 'u',
      productName: 'Phone $id',
      category: 'Others',
      purchaseDate: DateTime(2026),
      warrantyEndDate: end,
      purchaseAmount: 1,
      warrantyStatus: WarrantyStatus.active,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  final now = DateTime(2026, 1, 1, 12);

  test('reminds at 9 am, 90 to 1 days before the end', () {
    final reminders = ReminderService.upcoming(
      [_bill('a', DateTime(2026, 12, 31))],
      now,
    );
    expect(reminders.map((r) => r.daysLeft), [90, 60, 30, 15, 7, 1]);
    expect(reminders.last.at, DateTime(2026, 12, 30, 9));
    expect(reminders.map((r) => r.id).toSet(), hasLength(6));
  });

  test('skips times already past and bills with no warranty', () {
    final reminders = ReminderService.upcoming(
      [_bill('a', DateTime(2026, 1, 9)), _bill('b', null)],
      now,
    );
    expect(reminders.map((r) => r.daysLeft), [7, 1]);
  });

  test('keeps the soonest when there are too many', () {
    final bills = [
      for (var i = 0; i < 30; i++) _bill('$i', DateTime(2027, 1, 30 - i)),
    ];
    final reminders = ReminderService.upcoming(bills, now);
    expect(reminders, hasLength(ReminderService.maxScheduled));
    expect(reminders.first.at, DateTime(2027, 1, 1 - 90, 9));
  });

  group('sync', () {
    late _Bills bills;
    late _Notifications notifications;
    late ReminderService service;

    setUpAll(() => registerFallbackValue(
          WarrantyReminder(id: 0, productName: '', daysLeft: 1, at: now),
        ));

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      bills = _Bills();
      notifications = _Notifications();
      when(notifications.cancelScheduled).thenAnswer((_) async {});
      when(notifications.requestPermission).thenAnswer((_) async {});
      when(() => notifications.schedule(any())).thenAnswer((_) async {});
      service = ReminderService(
        bills,
        notifications,
        await SharedPreferences.getInstance(),
      );
    });

    void returnBills(Either<Failure, List<BillEntity>> result) => when(
          () => bills.getExpiringWarranties(any()),
        ).thenAnswer((_) async => result);

    test('replaces the old reminders', () async {
      final end = DateTime.now().add(const Duration(days: 5));
      returnBills(Right([_bill('a', end)]));
      await service.sync();
      verifyInOrder([
        notifications.cancelScheduled,
        () => notifications.schedule(any()),
      ]);
    });

    test('keeps existing reminders when bills cannot be loaded', () async {
      returnBills(Left(ServerFailure('offline')));
      await service.sync();
      verifyNever(notifications.cancelScheduled);
    });

    test('switching reminders off cancels them and sets no more', () async {
      returnBills(Right([_bill('a', DateTime(2099))]));
      await service.setEnabled(false);
      await service.sync();
      verify(notifications.cancelScheduled).called(2);
      verifyNever(() => notifications.schedule(any()));
    });

    test('a failure does not block later syncs', () async {
      returnBills(Right([_bill('a', DateTime(2099))]));
      when(notifications.cancelScheduled).thenThrow(Exception('boom'));
      await service.sync();
      when(notifications.cancelScheduled).thenAnswer((_) async {});
      await service.sync();
      verify(() => notifications.schedule(any())).called(6);
    });
  });
}
