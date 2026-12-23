import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:finbiz/data/services/api_client.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:finbiz/data/services/excel_import_service.dart';
import 'package:finbiz/data/services/smart_import_orchestrator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dummy Excel data imports and repeated file is skipped', () async {
    SharedPreferences.setMockInitialValues({});
    final client = ApiClient.instance;
    await client.initialize();
    final auth = AuthService(client);
    await auth.register(
      email: 'dummy-import@example.com',
      password: 'Finbiz123',
      fullName: 'Dummy Import',
      phone: '08123456789',
    );
    final profile = (await auth.getProfile())!.businessProfile;

    final service = ExcelImportService();
    final source = Excel.decodeBytes(service.createTemplateBytes());
    source['Kategori'].appendRow([
      TextCellValue('Kategori Dummy Uji'),
      TextCellValue('Pengeluaran'),
    ]);
    source['Transaksi_Manual'].appendRow([
      TextCellValue('Pengeluaran'),
      TextCellValue('Belanja dummy'),
      IntCellValue(125000),
      TextCellValue('Kategori Dummy Uji'),
      TextCellValue('Transaksi untuk pengujian impor Excel'),
    ]);
    final encoded = source.save();
    expect(encoded, isNotNull);

    final parsed = service.parse(Uint8List.fromList(encoded!));
    expect(parsed.fileErrors, isEmpty);
    expect(parsed.totalRows, 2);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(financeRepositoryProvider.future);
    final repository = container.read(financeRepositoryProvider.notifier);
    final preparation = repository.prepareWorkbook(
      parsedWorkbook: parsed,
      fileName: 'dummy_import.xlsx',
      fileHash: 'dummy-import-file-hash',
      currentProfile: profile,
    );

    expect(preparation.preview.fatalErrors, 0);
    expect(preparation.workbook.canImport, isTrue);
    expect(
      const SmartImportOrchestrator().canProceed(
        preparation: preparation,
        confirmation: const SmartImportConfirmation(
          acceptedAutoMatches: true,
          acceptedReview: true,
        ),
      ),
      isTrue,
    );

    final result = await repository.importWorkbook(
      workbook: preparation.workbook,
      fileName: 'dummy_import.xlsx',
      fileHash: 'dummy-import-file-hash',
      currentProfile: profile,
      skipRepeatedFile: true,
    );

    expect(result.imported, 2);
    expect(result.skipped, 0);
    final state = container.read(financeRepositoryProvider).requireValue;
    expect(
      state.categories.any((item) => item.name == 'Kategori Dummy Uji'),
      isTrue,
    );
    expect(
      state.transactions.any((item) => item.title == 'Belanja dummy'),
      isTrue,
    );
    expect(state.importHistory.last.importedCount, 2);

    final repeatedResult = await repository.importWorkbook(
      workbook: preparation.workbook,
      fileName: 'dummy_import.xlsx',
      fileHash: 'dummy-import-file-hash',
      currentProfile: profile,
      skipRepeatedFile: true,
    );

    expect(repeatedResult.imported, 0);
    expect(repeatedResult.skipped, 2);
    final repeatedState = container.read(financeRepositoryProvider).requireValue;
    expect(
      repeatedState.transactions.where((item) => item.title == 'Belanja dummy'),
      hasLength(1),
    );
    expect(repeatedState.importHistory, hasLength(2));
  });
}
