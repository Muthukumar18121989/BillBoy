import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/entities/bill_entity.dart';
import '../../../domain/repositories/bill_repository.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/errors/failures.dart';
import '../../../core/utils/either.dart';
import '../../../core/services/entitlement_service.dart';
import '../../../core/services/reminder_service.dart';
import '../../../core/utils/depreciation_calculator.dart';
import 'bill_event.dart';
import 'bill_state.dart';

class BillBloc extends Bloc<BillEvent, BillState> {
  final BillRepository _repository;
  final EntitlementService _entitlementService;
  final ReminderService _reminders;
  static const _uuid = Uuid();
  static const _exportLimit = 10000; // Firestore's maximum query limit

  BillBloc(this._repository, this._entitlementService, this._reminders)
      : super(BillInitialState()) {
    on<BillLoadEvent>(_onLoad);
    on<BillLoadMoreEvent>(_onLoadMore);
    on<BillCreateEvent>(_onCreate);
    on<BillUpdateEvent>(_onUpdate);
    on<BillDeleteEvent>(_onDelete);
    on<BillSearchEvent>(_onSearch);
    on<BillFilterEvent>(_onFilter);
    on<BillExtractOcrEvent>(_onExtractOcr);
    on<BillExportCsvEvent>(_onExportCsv);
    on<BillExportPdfEvent>(_onExportPdf);
  }

  Future<void> _onLoad(BillLoadEvent event, Emitter<BillState> emit) async {
    emit(BillLoadingState());
    final result = await _repository.getBills(
      page: event.page,
      pageSize: AppConstants.pageSize,
      filter: event.filter,
    );
    result.fold(
      (failure) => emit(BillErrorState(failure.message)),
      (bills) => emit(BillLoadedState(
        bills: bills,
        hasMore: bills.length == AppConstants.pageSize,
        currentPage: event.page,
        activeFilter: event.filter,
        totalCount: bills.length,
      )),
    );
  }

  Future<void> _onLoadMore(
      BillLoadMoreEvent event, Emitter<BillState> emit) async {
    final currentState = state;
    if (currentState is! BillLoadedState || !currentState.hasMore) return;

    final nextPage = currentState.currentPage + 1;
    final result = await _repository.getBills(
      page: nextPage,
      pageSize: AppConstants.pageSize,
      filter: event.filter ?? currentState.activeFilter,
    );
    result.fold(
      (failure) => emit(BillErrorState(failure.message)),
      (newBills) => emit(currentState.copyWith(
        bills: [...currentState.bills, ...newBills],
        hasMore: newBills.length == AppConstants.pageSize,
        currentPage: nextPage,
        totalCount: currentState.totalCount + newBills.length,
      )),
    );
  }

  Future<void> _onCreate(BillCreateEvent event, Emitter<BillState> emit) async {
    // Enforce free-tier bill limit before creating
    final canAdd = await _entitlementService.canAddBill(event.bill.userId);
    if (!canAdd) {
      emit(const BillLimitReachedState());
      return;
    }

    emit(BillSavingState());
    final id = event.bill.id.isEmpty ? _uuid.v4() : event.bill.id;
    final photos = await _uploadPhotos(event.photoPaths, id);
    final now = DateTime.now();
    final result = await _repository.createBill(_withComputedFields(
      event.bill,
      id: id,
      attachmentUrls: [...event.bill.attachmentUrls, ...photos.urls],
      createdAt: now,
      updatedAt: now,
    ));
    if (result.isLeft) {
      await _discard(photos.urls);
      emit(BillErrorState(result.left.message));
      return;
    }
    emit(BillCreatedState(result.right, photoFailed: photos.failed));
    _refreshReminders(result.right);
    add(const BillLoadEvent());
  }

  Future<void> _onUpdate(BillUpdateEvent event, Emitter<BillState> emit) async {
    emit(BillSavingState());
    final photos = await _uploadPhotos(event.photoPaths, event.bill.id);
    final result = await _repository.updateBill(_withComputedFields(
      event.bill,
      id: event.bill.id,
      attachmentUrls: [...event.bill.attachmentUrls, ...photos.urls],
      createdAt: event.bill.createdAt,
      updatedAt: DateTime.now(),
    ));
    if (result.isLeft) {
      await _discard(photos.urls);
      emit(BillErrorState(result.left.message));
      return;
    }
    // Only now does nothing point at the removed photos.
    await _discard(event.removedPhotoUrls);
    emit(BillUpdatedState(result.right, photoFailed: photos.failed));
    _refreshReminders(result.right);
    add(const BillLoadEvent());
  }

  /// Uploads what it can. A failed photo must not cost the user the details
  /// they typed, so the bill is saved anyway and the failure is reported.
  Future<({List<String> urls, bool failed})> _uploadPhotos(
    List<String> paths,
    String billId,
  ) async {
    final results = await Future.wait(
      paths.map((path) => _repository.uploadAttachment(path, billId)),
    );
    return (
      urls: [
        for (final r in results)
          if (r.isRight) r.right
      ],
      failed: results.any((r) => r.isLeft),
    );
  }

  Future<void> _discard(List<String> urls) =>
      Future.wait(urls.map(_repository.deleteAttachment));

  void _refreshReminders(BillEntity bill) {
    final end = bill.warrantyEndDate;
    if (end != null && end.isAfter(DateTime.now())) {
      unawaited(_reminders.requestPermission());
    }
    unawaited(_reminders.sync());
  }

  BillEntity _withComputedFields(
    BillEntity bill, {
    required String id,
    required List<String> attachmentUrls,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    final warrantyEnd = bill.hasWarranty
        ? DateTime(
            bill.purchaseDate.year,
            bill.purchaseDate.month + bill.warrantyMonths!,
            bill.purchaseDate.day,
          )
        : null;

    return BillEntity(
      id: id,
      userId: bill.userId,
      productName: bill.productName,
      category: bill.category,
      purchaseDate: bill.purchaseDate,
      billNumber: bill.billNumber,
      warrantyMonths: bill.warrantyMonths,
      warrantyEndDate: warrantyEnd,
      purchaseAmount: bill.purchaseAmount,
      taxAmount: bill.taxAmount,
      currentValue: DepreciationCalculator.calculateCurrentValue(
        purchaseAmount: bill.purchaseAmount,
        category: bill.category,
        purchaseDate: bill.purchaseDate,
      ),
      serialNumber: bill.serialNumber,
      imeiNumber: bill.imeiNumber,
      modelNumber: bill.modelNumber,
      brandName: bill.brandName,
      gstNumber: bill.gstNumber,
      storeName: bill.storeName,
      storeAddress: bill.storeAddress,
      attachmentUrls: attachmentUrls,
      thumbnailUrl: bill.thumbnailUrl,
      ocrText: bill.ocrText,
      notes: bill.notes,
      warrantyStatus: _computeWarrantyStatus(warrantyEnd),
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  Future<void> _onDelete(BillDeleteEvent event, Emitter<BillState> emit) async {
    final result = await _repository.deleteBill(event.id);
    result.fold(
      (failure) => emit(BillErrorState(failure.message)),
      (_) {
        emit(BillDeletedState(event.id));
        unawaited(_reminders.sync());
        add(const BillLoadEvent());
      },
    );
  }

  Future<void> _onSearch(BillSearchEvent event, Emitter<BillState> emit) async {
    if (event.query.isEmpty) {
      add(const BillLoadEvent());
      return;
    }
    final result = await _repository.searchBills(event.query);
    result.fold(
      (failure) => emit(BillErrorState(failure.message)),
      (results) =>
          emit(BillSearchResultState(results: results, query: event.query)),
    );
  }

  Future<void> _onFilter(BillFilterEvent event, Emitter<BillState> emit) async {
    add(BillLoadEvent(filter: event.filter));
  }

  Future<void> _onExtractOcr(
      BillExtractOcrEvent event, Emitter<BillState> emit) async {
    emit(BillOcrProcessingState());
    final result = event.isPdf
        ? await _repository.extractBillFromPdf(event.filePath)
        : await _repository.extractBillFromImage(event.filePath);
    result.fold(
      (failure) => emit(BillErrorState(failure.message)),
      (data) => emit(BillOcrExtractedState(data)),
    );
  }

  Future<void> _onExportCsv(
          BillExportCsvEvent event, Emitter<BillState> emit) =>
      _export('csv', _repository.exportToCsv, emit);

  Future<void> _onExportPdf(
          BillExportPdfEvent event, Emitter<BillState> emit) =>
      _export('pdf', _repository.exportToPdf, emit);

  Future<void> _export(
    String extension,
    Future<Either<Failure, void>> Function(List<BillEntity>, String) write,
    Emitter<BillState> emit,
  ) async {
    final previous = state;

    // Export every bill, not only the page currently on screen.
    final all = await _repository.getBills(pageSize: _exportLimit);
    if (all.isLeft) {
      emit(BillErrorState(all.left.message));
    } else {
      final dir = await getTemporaryDirectory();
      final filePath =
          '${dir.path}/billboy_export_${DateTime.now().millisecondsSinceEpoch}.$extension';
      final result = await write(all.right, filePath);
      result.fold(
        (failure) => emit(BillErrorState(failure.message)),
        (_) => emit(BillExportSuccessState(filePath)),
      );
    }

    // Put the bill list back on screen.
    emit(previous);
  }

  WarrantyStatus _computeWarrantyStatus(DateTime? warrantyEnd) {
    if (warrantyEnd == null) return WarrantyStatus.noWarranty;
    final now = DateTime.now();
    if (now.isAfter(warrantyEnd)) return WarrantyStatus.expired;
    if (warrantyEnd.difference(now).inDays <= 30)
      return WarrantyStatus.expiringSoon;
    return WarrantyStatus.active;
  }
}
