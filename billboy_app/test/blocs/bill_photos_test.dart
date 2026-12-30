import 'package:billboy/core/errors/failures.dart';
import 'package:billboy/core/services/entitlement_service.dart';
import 'package:billboy/core/services/reminder_service.dart';
import 'package:billboy/core/utils/either.dart';
import 'package:billboy/domain/entities/bill_entity.dart';
import 'package:billboy/domain/repositories/auth_repository.dart';
import 'package:billboy/domain/repositories/bill_repository.dart';
import 'package:billboy/presentation/blocs/auth/auth_bloc.dart';
import 'package:billboy/presentation/blocs/bill/bill_bloc.dart';
import 'package:billboy/presentation/blocs/bill/bill_event.dart';
import 'package:billboy/presentation/blocs/bill/bill_state.dart';
import 'package:billboy/presentation/pages/bill_capture/bill_form_page.dart';
import 'package:billboy/presentation/widgets/bill/photo_picker_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Bills extends Mock implements BillRepository {}

class _Auth extends Mock implements AuthRepository {}

class _Entitlement extends Mock implements EntitlementService {}

class _Reminders extends Mock implements ReminderService {}

BillEntity _bill({List<String> photos = const []}) => BillEntity(
      id: 'b1',
      userId: 'u1',
      productName: 'Phone',
      category: 'Electronics',
      purchaseDate: DateTime.now(),
      warrantyMonths: 12,
      purchaseAmount: 100,
      storeAddress: 'MG Road',
      attachmentUrls: photos,
      warrantyStatus: WarrantyStatus.active,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  late _Bills bills;
  late _Reminders reminders;
  late BillBloc bloc;

  setUpAll(() => registerFallbackValue(_bill()));

  setUp(() {
    bills = _Bills();
    reminders = _Reminders();
    final entitlement = _Entitlement();
    when(() => entitlement.canAddBill(any())).thenAnswer((_) async => true);
    when(reminders.sync).thenAnswer((_) async {});
    when(reminders.requestPermission).thenAnswer((_) async {});
    when(
      () => bills.getBills(
        page: any(named: 'page'),
        pageSize: any(named: 'pageSize'),
        filter: any(named: 'filter'),
      ),
    ).thenAnswer((_) async => const Right([]));
    when(() => bills.createBill(any())).thenAnswer(
      (i) async => Right(i.positionalArguments.first as BillEntity),
    );
    when(() => bills.updateBill(any())).thenAnswer(
      (i) async => Right(i.positionalArguments.first as BillEntity),
    );
    when(() => bills.uploadAttachment(any(), any())).thenAnswer(
      (i) async => i.positionalArguments.first == 'bad'
          ? Left(StorageFailure('no'))
          : Right('url-${i.positionalArguments.first}'),
    );
    when(() => bills.deleteAttachment(any()))
        .thenAnswer((_) async => const Right(null));
    bloc = BillBloc(bills, entitlement, reminders);
    addTearDown(bloc.close);
  });

  test('a new bill is saved with its photo and sets reminders', () async {
    bloc.add(BillCreateEvent(_bill(), photoPaths: const ['p']));
    final state = await bloc.stream.firstWhere((s) => s is BillCreatedState)
        as BillCreatedState;
    expect(state.bill.attachmentUrls, ['url-p']);
    expect(state.photoFailed, isFalse);
    await pumpEventQueue();
    verify(reminders.requestPermission).called(1);
    verify(reminders.sync).called(1);
  });

  test('a failed photo still saves the bill and says so', () async {
    bloc.add(BillCreateEvent(_bill(), photoPaths: const ['p', 'bad']));
    final state = await bloc.stream.firstWhere((s) => s is BillCreatedState)
        as BillCreatedState;
    expect(state.bill.attachmentUrls, ['url-p']);
    expect(state.photoFailed, isTrue);
  });

  test('photos are removed again when the bill cannot be saved', () async {
    when(() => bills.createBill(any()))
        .thenAnswer((_) async => Left(ServerFailure('no')));
    bloc.add(BillCreateEvent(_bill(), photoPaths: const ['p']));
    await bloc.stream.firstWhere((s) => s is BillErrorState);
    verify(() => bills.deleteAttachment('url-p')).called(1);
  });

  test('editing keeps, adds and removes photos', () async {
    bloc.add(BillUpdateEvent(
      _bill(photos: ['keep']),
      photoPaths: const ['new'],
      removedPhotoUrls: const ['old'],
    ));
    final state = await bloc.stream.firstWhere((s) => s is BillUpdatedState)
        as BillUpdatedState;
    expect(state.bill.attachmentUrls, ['keep', 'url-new']);
    expect(state.bill.storeAddress, 'MG Road');
    verify(() => bills.deleteAttachment('old')).called(1);
    verifyNever(() => bills.deleteAttachment('keep'));
  });

  Future<PhotoPickerField> openForm(WidgetTester tester, Widget form) async {
    tester.view.physicalSize = const Size(1400, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final auth = AuthBloc(_Auth());
    addTearDown(auth.close);
    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider.value(value: bloc),
        BlocProvider.value(value: auth),
      ],
      child: MaterialApp(home: form),
    ));
    await tester.pump();
    return tester.widget(find.byType(PhotoPickerField));
  }

  testWidgets('the photo just taken is on the form', (tester) async {
    final field = await openForm(
      tester,
      const BillFormPage(draft: BillDraft(photoPath: '/tmp/none.jpg')),
    );
    expect(field.paths, ['/tmp/none.jpg']);
    expect(find.text('AI Filled'), findsNothing);
  });

  testWidgets('editing shows saved photos and can remove one', (tester) async {
    await openForm(
      tester,
      BillFormPage(existingBill: _bill(photos: ['http://a', 'http://b'])),
    );
    await tester.tap(find.byTooltip('Remove photo').first);
    await tester.pump();
    expect(
      tester.widget<PhotoPickerField>(find.byType(PhotoPickerField)).urls,
      ['http://b'],
    );
  });
}
