import 'package:equatable/equatable.dart';
import '../../../domain/entities/bill_entity.dart';
import '../../../domain/repositories/bill_repository.dart';

abstract class BillEvent extends Equatable {
  const BillEvent();
  @override
  List<Object?> get props => [];
}

class BillLoadEvent extends BillEvent {
  final int page;
  final BillFilter? filter;
  const BillLoadEvent({this.page = 1, this.filter});

  @override
  List<Object?> get props => [page, filter];
}

class BillLoadMoreEvent extends BillEvent {
  final BillFilter? filter;
  const BillLoadMoreEvent({this.filter});
}

class BillCreateEvent extends BillEvent {
  final BillEntity bill;

  /// Photos on this phone to upload with the bill.
  final List<String> photoPaths;
  const BillCreateEvent(this.bill, {this.photoPaths = const []});

  @override
  List<Object?> get props => [bill, photoPaths];
}

class BillUpdateEvent extends BillEvent {
  /// `bill.attachmentUrls` holds the uploaded photos to keep.
  final BillEntity bill;
  final List<String> photoPaths;
  final List<String> removedPhotoUrls;
  const BillUpdateEvent(
    this.bill, {
    this.photoPaths = const [],
    this.removedPhotoUrls = const [],
  });

  @override
  List<Object?> get props => [bill.id, photoPaths, removedPhotoUrls];
}

class BillDeleteEvent extends BillEvent {
  final String id;
  const BillDeleteEvent(this.id);

  @override
  List<Object?> get props => [id];
}

class BillSearchEvent extends BillEvent {
  final String query;
  const BillSearchEvent(this.query);

  @override
  List<Object?> get props => [query];
}

class BillFilterEvent extends BillEvent {
  final BillFilter filter;
  const BillFilterEvent(this.filter);

  @override
  List<Object?> get props => [filter];
}

class BillExtractOcrEvent extends BillEvent {
  final String filePath;
  final bool isPdf;
  const BillExtractOcrEvent(this.filePath, {this.isPdf = false});

  @override
  List<Object?> get props => [filePath];
}

class BillExportCsvEvent extends BillEvent {}

class BillExportPdfEvent extends BillEvent {}
