import 'package:billboy/core/di/injection_container.dart' as di;
import 'package:billboy/core/services/admob_service.dart';
import 'package:billboy/core/services/entitlement_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _options = CoreFirebaseOptions(
  apiKey: 'test',
  appId: 'test',
  messagingSenderId: 'test',
  projectId: 'test',
  storageBucket: 'test-bucket',
);

class _FakeFirebaseCore implements TestFirebaseCoreHostApi {
  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions initializeAppRequest,
  ) async =>
      CoreInitializeResponse(
        name: appName,
        options: _options,
        pluginConstants: {},
      );

  @override
  Future<List<CoreInitializeResponse>> initializeCore() async => [
        CoreInitializeResponse(
          name: defaultFirebaseAppName,
          options: _options,
          pluginConstants: {},
        ),
      ];

  @override
  Future<CoreFirebaseOptions> optionsFromResource() async => _options;
}

/// Runs the real startup wiring. If a service is resolved before it is
/// registered, `di.init()` throws and the app never reaches `runApp`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    TestFirebaseCoreHostApi.setUp(_FakeFirebaseCore());
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async => true,
    );
    messenger.setMockMessageHandler(
      'plugins.flutter.io/google_mobile_ads',
      (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null),
    );
    await Firebase.initializeApp();
  });

  tearDown(() => di.sl.reset());

  test('init() registers every service in dependency order', () async {
    await di.init();

    expect(di.sl.isRegistered<EntitlementService>(), isTrue);
    expect(di.sl.isRegistered<AdMobService>(), isTrue);
  });
}
