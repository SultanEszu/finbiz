import '../models/business_models.dart';
import '../models/finance_models.dart';
import 'excel_import_service.dart';

class SmartImportPreparation {
  const SmartImportPreparation({required this.workbook, required this.preview});

  final ExcelImportWorkbook workbook;
  final SmartImportPreview preview;

  bool get canConfirm =>
      workbook.canImport && preview.needReview == 0 && preview.fatalErrors == 0;
}

class SmartImportConfirmation {
  const SmartImportConfirmation({
    required this.acceptedAutoMatches,
    required this.acceptedReview,
  });

  final bool acceptedAutoMatches;
  final bool acceptedReview;

  bool get isComplete => acceptedAutoMatches && (acceptedReview || false);
}

class SmartImportOrchestrator {
  const SmartImportOrchestrator();

  SmartImportPreparation prepare({
    required ExcelImportWorkbook parsedWorkbook,
    required String fileName,
    required String fileHash,
    required BusinessProfile currentProfile,
    required List<FinanceCategory> existingCategories,
    required List<BusinessProduct> existingProducts,
    required List<SavingsTarget> existingSavings,
  }) {
    final service = ExcelImportService();
    final repaired = service.repairWorkbook(parsedWorkbook);
    final validated = service.validate(
      repaired,
      currentProfile: currentProfile,
      existingCategories: existingCategories,
      existingProducts: existingProducts,
      existingSavings: existingSavings,
    );
    final preview = service.createPreview(
      workbook: validated,
      fileName: fileName,
      fileHash: fileHash,
    );
    return SmartImportPreparation(workbook: validated, preview: preview);
  }

  bool canProceed({
    required SmartImportPreparation preparation,
    required SmartImportConfirmation confirmation,
  }) {
    if (!preparation.workbook.canImport ||
        preparation.preview.fatalErrors != 0) {
      return false;
    }
    if (preparation.preview.autoMatched > 0 &&
        !confirmation.acceptedAutoMatches) {
      return false;
    }
    if (preparation.preview.needReview > 0 && !confirmation.acceptedReview) {
      return false;
    }
    return true;
  }
}
