import 'dart:io';

import 'package:billboy/core/services/attachment_storage.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Storage extends Mock implements FirebaseStorage {}

class _Ref extends Mock implements Reference {}

class _Task extends Fake implements UploadTask {
  @override
  Future<S> then<S>(
    dynamic Function(TaskSnapshot) onValue, {
    Function? onError,
  }) =>
      Future.value(_Snapshot()).then((s) async => await onValue(s) as S);
}

class _Snapshot extends Fake implements TaskSnapshot {}

void main() {
  late _Storage storage;
  late _Ref ref;

  setUpAll(() {
    registerFallbackValue(File(''));
    registerFallbackValue(SettableMetadata());
  });

  setUp(() {
    storage = _Storage();
    ref = _Ref();
    when(() => storage.ref(any())).thenReturn(ref);
    when(() => storage.refFromURL(any())).thenReturn(ref);
  });

  test('uploads to the owner folder with an image content type', () async {
    when(() => ref.putFile(any(), any())).thenAnswer((_) => _Task());
    when(ref.getDownloadURL).thenAnswer((_) async => 'https://photo');

    final url = await AttachmentStorage(storage)
        .upload(filePath: '/tmp/a.PNG', userId: 'u1', billId: 'b1');

    expect(url, 'https://photo');
    final path = verify(() => storage.ref(captureAny())).captured.single;
    expect(path, matches(r'^bills/u1/b1/[0-9a-f-]{36}\.png$'));
    final metadata = verify(() => ref.putFile(any(), captureAny()))
        .captured
        .single as SettableMetadata;
    expect(metadata.contentType, 'image/png');
  });

  test('a photo that is already gone does not block deletion', () async {
    when(ref.delete).thenThrow(
      FirebaseException(plugin: 'storage', code: 'object-not-found'),
    );
    await AttachmentStorage(storage).deleteAll(['a', 'b']);
    verify(ref.delete).called(2);
  });

  test('other delete errors are reported', () async {
    when(ref.delete).thenThrow(
      FirebaseException(plugin: 'storage', code: 'unauthorized'),
    );
    await expectLater(
      AttachmentStorage(storage).deleteAll(['a']),
      throwsA(isA<FirebaseException>()),
    );
  });
}
