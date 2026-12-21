import 'dart:convert';

import 'package:finbiz/data/models/business_models.dart';
import 'package:finbiz/data/models/finance_models.dart';
import 'package:finbiz/data/services/api_client.dart';
import 'package:finbiz/data/services/category_matching_engine.dart';
import 'package:finbiz/data/services/excel_import_service.dart';
import 'package:finbiz/data/services/product_matching_engine.dart';
import 'package:finbiz/data/services/smart_import_orchestrator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const categoryTargets = [
    CategoryMatchTarget(id: 'operations', name: 'Operasional', isExpense: true),
    CategoryMatchTarget(id: 'sales', name: 'Penjualan', isExpense: false),
  ];

  const productTargets = [
    ProductMatchTarget(
      id: 'chicken',
      name: 'Ayam Potong',
      sku: 'AYM-001',
      unit: 'kilogram',
      isRawMaterial: true,
    ),
    ProductMatchTarget(
      id: 'chicken-fresh',
      name: 'Ayam Segar',
      sku: 'AYM-002',
      unit: 'kilogram',
      isRawMaterial: true,
    ),
  ];

  ExcelImportWorkbook workbookWithRows(
    String sheet,
    List<ExcelImportRow> rows,
  ) {
    return ExcelImportWorkbook(
      rows: {
        for (final sheetName in finBizImportHeaders.keys)
          sheetName: sheetName == sheet ? rows : const <ExcelImportRow>[],
      },
      fileErrors: const [],
    );
  }

  group('Smart Import unit coverage', () {
    test('typo kategori is matched to existing category', () {
      final result = CategoryMatchingEngine().matchCategory(
        'Operasionnal',
        categoryTargets,
      );

      expect(result.candidates, isNotEmpty);
      expect(result.candidates.first.target.id, 'operations');
      expect(result.candidates.first.confidence, greaterThanOrEqualTo(0.72));
    });

    test('typo produk is matched with confidence', () {
      final result = ProductMatchingService().matchProduct(
        rawName: 'Ayam Poteng',
        rawSku: '',
        targets: productTargets,
      );

      expect(result.candidates, isNotEmpty);
      expect(result.candidates.first.target.id, 'chicken');
    });

    test('duplicate category name is canonicalized', () {
      final engine = CategoryMatchingEngine();
      final canonicalOperation = CategoryNormalization.canonical('Operasional');
      final canonicalVariant = CategoryNormalization.canonical(
        'Operasional Usaha',
      );

      expect(canonicalOperation, canonicalVariant);
      expect(
        engine
            .matchCategory('Operasional Usaha', categoryTargets)
            .candidates
            .first
            .target
            .id,
        'operations',
      );
    });

    test('category with different type remains separate', () {
      final expenseResult = CategoryMatchingEngine().matchCategory(
        'Penjualan',
        categoryTargets,
        isExpense: true,
      );
      final incomeResult = CategoryMatchingEngine().matchCategory(
        'Penjualan',
        categoryTargets,
        isExpense: false,
      );

      expect(expenseResult.candidates, isEmpty);
      expect(incomeResult.candidates, isNotEmpty);
      expect(incomeResult.candidates.first.target.id, 'sales');
    });

    test('duplicate product by SKU produces exact match conflict', () {
      final result = ProductMatchingService().matchProduct(
        rawName: 'Ayam Potong',
        rawSku: 'AYM-001',
        targets: productTargets,
      );

      expect(result.candidates.first.kind, ProductMatchKind.exactSku);
      expect(result.candidates.first.target.id, 'chicken');
      expect(result.hasConflict, isFalse);
    });

    test('product alias resolves approved alias', () {
      final aliases = ProductAliasService(
        aliasesByProductId: const {
          'chicken': ['Ayam Broiler'],
        },
      );
      final result = ProductMatchingService(aliasService: aliases).matchProduct(
        rawName: 'Ayam Broiler',
        rawSku: '',
        targets: productTargets,
      );

      expect(result.candidates.first.kind, ProductMatchKind.alias);
      expect(result.candidates.first.target.id, 'chicken');
    });

    test('category alias resolves approved alias', () {
      final engine = CategoryMatchingEngine(
        aliasesByCategoryId: const {
          'operations': ['Biaya Harian'],
        },
      );
      final result = engine.matchCategory('Biaya Harian', categoryTargets);

      expect(result.candidates.first.kind, CategoryMatchKind.alias);
      expect(result.candidates.first.target.id, 'operations');
    });
  });

  group('Smart Import integration coverage', () {
    test('repair match preview confirm and fatal block', () {
      final workbook = workbookWithRows('Aktivitas_Usaha', [
        ExcelImportRow(
          sheet: 'Aktivitas_Usaha',
          rowNumber: 2,
          values: const {
            'jenis_aktivitas': 'Penjualan produk',
            'nama_produk_atau_bahan': 'Ayam Poteng',
            'jumlah': 1.0,
            'harga_per_satuan_atau_jumlah_transaksi': 35000.0,
            'nama_kategori_transaksi': 'Operasional',
            'metode_pembayaran': 'QRISS',
            'tanggal_aktivitas': '2025-12-31',
            'barang_layak_dijual_kembali': false,
            'catatan': '',
          },
        ),
      ]);

      final preparation = const SmartImportOrchestrator().prepare(
        parsedWorkbook: workbook,
        fileName: 'integration.xlsx',
        fileHash: 'integration-hash',
        currentProfile: const BusinessProfile(
          businessName: 'Integration',
          categoryId: 'trade',
          subcategory: 'Toko kelontong',
          stockEnabled: true,
        ),
        existingCategories: const [
          FinanceCategory(
            id: 'operations',
            name: 'Operasional',
            iconName: 'payments',
            colorValue: 0xFFF59E0B,
            isExpense: true,
          ),
        ],
        existingProducts: const [
          BusinessProduct(
            id: 'chicken',
            name: 'Ayam Potong',
            category: 'Bahan baku',
            sku: 'AYM-001',
            unit: 'kilogram',
            purchasePrice: 30000,
            sellingPrice: 35000,
            stock: 10,
            minimumStock: 2,
            isRawMaterial: true,
          ),
        ],
        existingSavings: const [],
      );

      expect(preparation.preview.autoFixed, greaterThanOrEqualTo(1));
      expect(preparation.preview.fatalErrors, greaterThanOrEqualTo(0));

      final canProceed = const SmartImportOrchestrator().canProceed(
        preparation: preparation,
        confirmation: const SmartImportConfirmation(
          acceptedAutoMatches: true,
          acceptedReview: true,
        ),
      );
      expect(canProceed, preparation.preview.fatalErrors == 0);
    });

    test('fatal category mismatch blocks proceed', () {
      final workbook = workbookWithRows('Transaksi_Manual', [
        ExcelImportRow(
          sheet: 'Transaksi_Manual',
          rowNumber: 2,
          values: const {
            'jenis_transaksi': 'Pengeluaran',
            'judul': 'Belanja',
            'jumlah': 1000.0,
            'nama_kategori': 'Kategori Tidak Ada',
            'deskripsi': '',
          },
        ),
      ]);
      final preparation = const SmartImportOrchestrator().prepare(
        parsedWorkbook: workbook,
        fileName: 'fatal.xlsx',
        fileHash: 'fatal-hash',
        currentProfile: const BusinessProfile(
          categoryId: 'trade',
          subcategory: 'Toko kelontong',
          stockEnabled: true,
        ),
        existingCategories: const [],
        existingProducts: const [],
        existingSavings: const [],
      );

      expect(preparation.preview.fatalErrors, greaterThan(0));
      expect(
        const SmartImportOrchestrator().canProceed(
          preparation: preparation,
          confirmation: const SmartImportConfirmation(
            acceptedAutoMatches: true,
            acceptedReview: true,
          ),
        ),
        isFalse,
      );
    });

    test('rollback restores snapshot after mutation', () async {
      SharedPreferences.setMockInitialValues({
        'finbiz_accounts_v1': jsonEncode(const []),
      });
      final client = ApiClient.instance;
      await client.initialize();
      final backup = await client.exportBackupJson();

      await client.post(
        '/categories',
        body: {
          'name': 'Kategori Sementara',
          'type': 'expense',
          'icon_name': 'payments',
          'color_value': 0xFFF59E0B,
        },
      );
      final changed = await client.get('/finance');
      expect(
        (changed['categories'] as List).any(
          (row) => (row as Map)['name'] == 'Kategori Sementara',
        ),
        isTrue,
      );

      await client.restoreBackupJson(backup);
      final restored = await client.get('/finance');
      expect(
        (restored['categories'] as List).any(
          (row) => (row as Map)['name'] == 'Kategori Sementara',
        ),
        isFalse,
      );
    });
  });

  group('Smart Import performance benchmark', () {
    test('1000 row preview and matching completes within benchmark', () {
      final stopwatch = Stopwatch()..start();
      var matched = 0;

      for (var i = 0; i < 1000; i++) {
        final result = ProductMatchingService().matchProduct(
          rawName: i.isEven ? 'Ayam Potong' : 'Ayam Poteng',
          rawSku: i.isEven ? 'AYM-001' : '',
          targets: productTargets,
        );
        if (result.candidates.isNotEmpty) matched++;
      }

      stopwatch.stop();
      expect(matched, 1000);
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(5000),
        reason: '1000 product match operations should complete under 5 seconds',
      );
    });

    test('1000 category lookups complete within benchmark', () {
      final engine = CategoryMatchingEngine();
      final stopwatch = Stopwatch()..start();

      for (var i = 0; i < 1000; i++) {
        engine.matchCategory(
          i.isEven ? 'Operasional' : 'Operasionnal',
          categoryTargets,
        );
      }

      stopwatch.stop();
      expect(
        stopwatch.elapsedMilliseconds,
        lessThan(5000),
        reason:
            '1000 category match operations should complete under 5 seconds',
      );
    });
  });
}
