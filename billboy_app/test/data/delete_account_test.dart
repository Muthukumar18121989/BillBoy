import 'package:billboy/core/errors/exceptions.dart';
import 'package:billboy/core/services/attachment_storage.dart';
import 'package:billboy/data/datasources/remote/auth_remote_datasource.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _UserInfo extends Mock implements UserInfo {}

class _Credential extends Mock implements UserCredential {}

class _Firestore extends Mock implements FirebaseFirestore {}

class _Attachments extends Mock implements AttachmentStorage {}

class _Batch extends Mock implements WriteBatch {}

// ignore: subtype_of_sealed_class
class _Collection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _Query extends Mock implements Query<Map<String, dynamic>> {}

class _Snapshot extends Mock implements QuerySnapshot<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _BillDoc extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class _Ref extends Mock implements DocumentReference<Map<String, dynamic>> {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Firestore firestore;
  late _User user;
  late _Ref profile;
  late List<_Batch> batches;
  late _Attachments attachments;
  late AuthRemoteDataSourceImpl dataSource;

  setUpAll(() {
    registerFallbackValue(
      EmailAuthProvider.credential(email: 'a@b.c', password: 'x'),
    );
    registerFallbackValue(_Ref());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/google_sign_in'),
      (_) async => null,
    );
  });

  setUp(() {
    final auth = _Auth();
    firestore = _Firestore();
    user = _User();
    profile = _Ref();
    batches = [];
    attachments = _Attachments();
    when(() => attachments.deleteAll(any())).thenAnswer((_) async {});

    final provider = _UserInfo();
    when(() => provider.providerId).thenReturn('password');
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.uid).thenReturn('u1');
    when(() => user.email).thenReturn('a@b.c');
    when(() => user.providerData).thenReturn([provider]);
    when(user.delete).thenAnswer((_) async {});

    final users = _Collection();
    final bills = _Collection();
    final query = _Query();
    final snapshot = _Snapshot();
    when(() => firestore.collection('users')).thenReturn(users);
    when(() => firestore.collection('bills')).thenReturn(bills);
    when(() => users.doc('u1')).thenReturn(profile);
    when(profile.delete).thenAnswer((_) async {});
    when(() => bills.where('userId', isEqualTo: 'u1')).thenReturn(query);
    when(query.get).thenAnswer((_) async => snapshot);
    final docs = List.generate(1001, (_) {
      final doc = _BillDoc();
      when(() => doc.reference).thenReturn(_Ref());
      when(doc.data).thenReturn({
        'attachmentUrls': ['photo'],
      });
      return doc;
    });
    when(() => snapshot.docs).thenReturn(docs);
    when(firestore.batch).thenAnswer((_) {
      final batch = _Batch();
      when(batch.commit).thenAnswer((_) async {});
      batches.add(batch);
      return batch;
    });

    dataSource = AuthRemoteDataSourceImpl(auth, firestore, attachments);
  });

  test('a wrong password deletes nothing', () async {
    when(
      () => user.reauthenticateWithCredential(any()),
    ).thenThrow(FirebaseAuthException(code: 'invalid-credential'));

    await expectLater(
      dataSource.deleteAccount(password: 'wrong'),
      throwsA(isA<AuthException>()),
    );

    expect(batches, isEmpty);
    verifyNever(() => attachments.deleteAll(any()));
    verifyNever(profile.delete);
    verifyNever(user.delete);
  });

  test('a missing password deletes nothing', () async {
    await expectLater(
      dataSource.deleteAccount(),
      throwsA(isA<AuthException>()),
    );
    expect(batches, isEmpty);
    verifyNever(user.delete);
  });

  test('deletes bills in batches of 500, then profile, then login', () async {
    when(
      () => user.reauthenticateWithCredential(any()),
    ).thenAnswer((_) async => _Credential());

    await dataSource.deleteAccount(password: 'right');

    verify(() => attachments.deleteAll(['photo'])).called(1001);
    expect(batches, hasLength(3));
    verify(() => batches.first.delete(any())).called(500);
    verify(() => batches.last.delete(any())).called(1);
    verifyInOrder([
      () => user.reauthenticateWithCredential(any()),
      profile.delete,
      user.delete,
    ]);
  });
}
