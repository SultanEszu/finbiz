import 'package:flutter_test/flutter_test.dart';
import 'package:finbiz/data/models/business_models.dart';
import 'package:finbiz/data/services/excel_import_service.dart';
import 'package:finbiz/data/services/smart_import_orchestrator.dart';

void main() {
  ExcelImportWorkbook emptyWorkbook({
    Map<String, List<ExcelImportRow>> overrides =
        const <String, List<ExcelImportRow>>{},
  }) {
    return ExcelImportWorkbook(
      rows: {
        for (final sheet in finBizImportHeaders.keys)
          sheet: overrides[sheet] ?? const <ExcelImportRow>[],
      },
      fileErrors: const [],
    );
  }

  const profile = BusinessProfile(
    businessName: 'Toko Test',
    categoryId: 'trade',
    subcategory: 'Toko kelontong',
    stockEnabled: true,
  );
  const products = [
    BusinessProduct(
      id: 'ayam-potong',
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
  ];

  test('repair happens before validation and preview', () {
    final workbook = emptyWorkbook(
      overrides: {
        'Aktivitas_Usaha': [
          ExcelImportRow(
            sheet: 'Aktivitas_Usaha',
            rowNumber: 2,
            values: const {
              'jenis_aktivitas': 'Penjualan produk',
              'nama_produk_atau_bahan': 'Ayam Potong',
              'jumlah': 1.0,
              'harga_per_satuan_atau_jumlah_transaksi': 35000.0,
              'nama_kategori_transaksi': 'Penjualan produk',
              'metode_pembayaran': 'QRISS',
              'tanggal_aktivitas': '2025-12-31',
              'barang_layak_dijual_kembali': false,
              'catatan': 'Tes',
            },
          ),
        ],
      },
    );

    final preparation = const SmartImportOrchestrator().prepare(
      parsedWorkbook: workbook,
      fileName: 'smart.xlsx',
      fileHash: 'abc',
      currentProfile: profile,
      existingCategories: const [],
      existingProducts: products,
      existingSavings: const [],
    );

    expect(
      preparation.workbook
          .rowsFor('Aktivitas_Usaha')
          .first
          .values['metode_pembayaran'],
      'QRIS',
    );
    expect(preparation.preview.autoFixed, greaterThanOrEqualTo(1));
  });

  test('fatal validation blocks Smart Import proceed', () {
    final workbook = emptyWorkbook(
      overrides: {
        'Aktivitas_Usaha': [
          ExcelImportRow(
            sheet: 'Aktivitas_Usaha',
            rowNumber: 2,
            values: const {
              'jenis_aktivitas': 'Tidak dikenal',
              'nama_produk_atau_bahan': 'Ayam Potong',
              'jumlah': 1.0,
              'harga_per_satuan_atau_jumlah_transaksi': 35000.0,
              'nama_kategori_transaksi': 'Penjualan produk',
              'metode_pembayaran': 'QRISS',
              'tanggal_aktivitas': '2025-12-31',
              'barang_layak_dijual_kembali': false,
              'catatan': '',
            },
          ),
        ],
      },
    );

    final preparation = const SmartImportOrchestrator().prepare(
      parsedWorkbook: workbook,
      fileName: 'invalid.xlsx',
      fileHash: 'def',
      currentProfile: profile,
      existingCategories: const [],
      existingProducts: products,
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

  test('confirmation is required for review state', () {
    final preparation = SmartImportPreparation(
      workbook: emptyWorkbook(
        overrides: {
          'Kategori': [
            ExcelImportRow(
              sheet: 'Kategori',
              rowNumber: 2,
              values: const {
                'nama_kategori': 'Operasional',
                'jenis': 'Pengeluaran',
              },
            ),
          ],
        },
      ),
      preview: const SmartImportPreview(
        fileName: 'review.xlsx',
        fileHash: 'ghi',
        totalData: 1,
        autoFixed: 0,
        autoMatched: 0,
        needReview: 1,
        fatalErrors: 0,
        sheets: [],
      ),
    );

    const orchestrator = SmartImportOrchestrator();
    expect(
      orchestrator.canProceed(
        preparation: preparation,
        confirmation: const SmartImportConfirmation(
          acceptedAutoMatches: true,
          acceptedReview: false,
        ),
      ),
      isFalse,
    );
    expect(
      orchestrator.canProceed(
        preparation: preparation,
        confirmation: const SmartImportConfirmation(
          acceptedAutoMatches: true,
          acceptedReview: true,
        ),
      ),
      isTrue,
    );
  });
}
