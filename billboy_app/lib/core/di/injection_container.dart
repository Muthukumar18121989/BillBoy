import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../data/datasources/local/bill_local_datasource.dart';
import '../../data/datasources/remote/bill_remote_datasource.dart';
import '../../data/datasources/remote/auth_remote_datasource.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/bill_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/bill_repository.dart';
import '../../presentation/blocs/auth/auth_bloc.dart';
import '../../presentation/blocs/bill/bill_bloc.dart';
import '../../presentation/blocs/dashboard/dashboard_bloc.dart';
import '../../presentation/blocs/warranty/warranty_bloc.dart';
import '../config/app_config.dart';
import '../network/dio_client.dart';
import '../services/admob_service.dart';
import '../services/analytics_service.dart';
import '../services/attachment_storage.dart';
import '../services/entitlement_service.dart';
import '../services/notification_service.dart';
import '../services/ocr_service.dart';
import '../services/purchase_service.dart';
import '../services/reminder_service.dart';
import '../../data/datasources/remote/subscription_remote_datasource.dart';
import '../../data/repositories/subscription_repository_impl.dart';
import '../../domain/repositories/subscription_repository.dart';
import '../../presentation/blocs/subscription/subscription_bloc.dart';

final sl = GetIt.instance;

/// Billing and ads are optional: a missing Play Store or a failed ad SDK must
/// never stop the app from opening.
void _startInBackground(String name, Future<void> Function() start) {
  unawaited(
    Future.sync(start).catchError(
      (Object e) => debugPrint('$name failed to start: $e'),
    ),
  );
}

Future<void> init() async {
  // External
  final prefs = await SharedPreferences.getInstance();
  sl.registerSingleton<SharedPreferences>(prefs);

  sl.registerSingleton<FirebaseAuth>(FirebaseAuth.instance);
  sl.registerSingleton<FirebaseFirestore>(FirebaseFirestore.instance);
  sl.registerSingleton<FirebaseStorage>(FirebaseStorage.instance);

  // Network
  sl.registerSingleton<Dio>(DioClient.createDio(prefs));

  // Services
  sl.registerSingleton<AnalyticsService>(AnalyticsService());
  sl.registerSingleton<NotificationService>(NotificationService());
  sl.registerSingleton<OcrService>(OcrService());
  sl.registerSingleton<PurchaseService>(PurchaseService());

  try {
    await sl<NotificationService>().initialize();
  } catch (e) {
    debugPrint('NotificationService failed to start: $e');
  }
  if (AppConfig.purchasesEnabled) {
    _startInBackground('PurchaseService', sl<PurchaseService>().initialize);
  }

  sl.registerLazySingleton<AttachmentStorage>(
    () => AttachmentStorage(sl<FirebaseStorage>()),
  );
  sl.registerLazySingleton<ReminderService>(
    () => ReminderService(
      sl<BillRepository>(),
      sl<NotificationService>(),
      prefs,
    ),
  );

  // Data Sources
  sl.registerLazySingleton<AuthRemoteDataSource>(
    () => AuthRemoteDataSourceImpl(
        sl<FirebaseAuth>(), sl<FirebaseFirestore>(), sl<AttachmentStorage>()),
  );

  sl.registerLazySingleton<BillRemoteDataSource>(
    () => BillRemoteDataSourceImpl(
        sl<FirebaseFirestore>(), sl<AttachmentStorage>()),
  );

  sl.registerLazySingleton<BillLocalDataSource>(
    () => BillLocalDataSourceImpl(sl<SharedPreferences>()),
  );

  // Repositories
  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(
      sl<AuthRemoteDataSource>(),
      sl<BillLocalDataSource>(),
      sl<ReminderService>(),
    ),
  );

  sl.registerLazySingleton<BillRepository>(
    () => BillRepositoryImpl(
      sl<BillRemoteDataSource>(),
      sl<BillLocalDataSource>(),
      sl<OcrService>(),
    ),
  );

  // Subscription data layer
  sl.registerLazySingleton<SubscriptionRemoteDataSource>(
    () => SubscriptionRemoteDataSourceImpl(sl<FirebaseFirestore>()),
  );

  sl.registerLazySingleton<SubscriptionRepository>(
    () => SubscriptionRepositoryImpl(sl<SubscriptionRemoteDataSource>()),
  );

  sl.registerSingleton<EntitlementService>(
    EntitlementService(sl<SubscriptionRepository>()),
  );

  // Must come after EntitlementService: it is resolved here, not lazily.
  sl.registerSingleton<AdMobService>(AdMobService(sl<EntitlementService>()));
  _startInBackground('AdMobService', sl<AdMobService>().initialize);

  // BLoCs
  sl.registerFactory<AuthBloc>(() => AuthBloc(sl<AuthRepository>()));
  sl.registerFactory<BillBloc>(() => BillBloc(
      sl<BillRepository>(), sl<EntitlementService>(), sl<ReminderService>()));
  sl.registerFactory<DashboardBloc>(() => DashboardBloc(sl<BillRepository>()));
  sl.registerFactory<WarrantyBloc>(() => WarrantyBloc(sl<BillRepository>()));
  sl.registerFactory<SubscriptionBloc>(
    () => SubscriptionBloc(
        sl<SubscriptionRepository>(), sl<EntitlementService>()),
  );
}
