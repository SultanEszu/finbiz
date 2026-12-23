import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finbiz/data/services/excel_import_service.dart';

void main() {
  const service = _PreviewTestService();

  group('ExcelImportService parsing', () {
    test('generated template parses with all required sheets', () {
      final workbook = ExcelImportService().parse(
        ExcelImportService().createTemplateBytes(),
      );

      expect(workbook.fileErrors, isEmpty);
      expect(workbook.rows.keys, containsAll(finBizImportHeaders.keys));
      expect(workbook.totalRows, 0);
    });

    test('reads rows filled into a generated template', () {
      final service = ExcelImportService();
      final source = Excel.decodeBytes(service.createTemplateBytes());
      source['Kategori'].appendRow([
        TextCellValue('Operasional'),
        TextCellValue('Pengeluaran'),
      ]);
      final bytes = source.save();
      expect(bytes, isNotNull);

      final workbook = service.parse(Uint8List.fromList(bytes!));

      expect(workbook.fileErrors, isEmpty);
      expect(workbook.rowsFor('Kategori'), hasLength(1));
      expect(
        workbook.rowsFor('Kategori').single.values,
        {'nama_kategori': 'Operasional', 'jenis': 'Pengeluaran'},
      );
    });

    test('invalid xlsx bytes return a readable file error', () {
      final workbook = ExcelImportService().parse(
        Uint8List.fromList('not an xlsx workbook'.codeUnits),
      );

      expect(workbook.fileErrors, isNotEmpty);
      expect(workbook.fileErrors.first, contains('.xlsx yang valid'));
    });
  });

  group('SmartImportPreview', () {
    test('counts total, repair, match, review, and fatal rows', () {
      const workbook = ExcelImportWorkbook(
        rows: {
          'Aktivitas_Usaha': [
            ExcelImportRow(
              sheet: 'Aktivitas_Usaha',
              rowNumber: 2,
              values: {'metode_pembayaran': 'QRIS'},
              warnings: [
                'metode_pembayaran: diperbaiki otomatis "QRISS" → "QRIS".',
              ],
            ),
            ExcelImportRow(
              sheet: 'Aktivitas_Usaha',
              rowNumber: 3,
              values: {'nama_produk_atau_bahan': 'Ayam Segar'},
              warnings: [
                'nama_produk: Kemungkinan cocok dengan "Ayam Potong" (88%, fuzzy).',
              ],
            ),
            ExcelImportRow(
              sheet: 'Aktivitas_Usaha',
              rowNumber: 4,
              values: {'nama_produk_atau_bahan': 'Ayam'},
              warnings: [
                'nama_produk: Nama ambigu; kandidat terdekat: Ayam Potong, Ayam Segar.',
              ],
            ),
            ExcelImportRow(
              sheet: 'Aktivitas_Usaha',
              rowNumber: 5,
              values: {'jumlah': 0},
              errors: ['jumlah: Harus lebih dari nol.'],
            ),
          ],
        },
        fileErrors: ['Sheet "Kategori" tidak ditemukan.'],
      );

      final preview = service.createPreview(workbook);

      expect(preview.totalData, 4);
      expect(preview.autoFixed, 1);
      expect(preview.autoMatched, 1);
      expect(preview.needReview, 1);
      expect(preview.fatalErrors, 2);
      expect(preview.canImport, isFalse);
      expect(preview.sheets.single.sheet, 'Aktivitas_Usaha');
      expect(preview.sheets.single.total, 4);
    });

    test('serializes preview as API-compatible JSON', () {
      const workbook = ExcelImportWorkbook(
        rows: {
          'Kategori': [
            ExcelImportRow(
              sheet: 'Kategori',
              rowNumber: 2,
              values: {'nama_kategori': 'Operasional'},
            ),
          ],
        },
        fileErrors: [],
      );

      final preview = service.createPreview(workbook).toJson();

      expect(preview['total_data'], 1);
      expect(preview['can_import'], isTrue);
      expect(preview['sheets'], isA<List>());
    });

    test('fromJson restores preview data', () {
      final source = const SmartImportPreview(
        fileName: 'test.xlsx',
        fileHash: 'abc',
        totalData: 2,
        autoFixed: 1,
        autoMatched: 1,
        needReview: 0,
        fatalErrors: 0,
        sheets: [],
      ).toJson();

      final restored = SmartImportPreview.fromJson(source);

      expect(restored.fileName, 'test.xlsx');
      expect(restored.fileHash, 'abc');
      expect(restored.totalData, 2);
      expect(restored.canImport, isTrue);
    });
  });
}

class _PreviewTestService {
  const _PreviewTestService();

  SmartImportPreview createPreview(ExcelImportWorkbook workbook) =>
      ExcelImportService().createPreview(
        workbook: workbook,
        fileName: 'test.xlsx',
        fileHash: 'abc',
      );
}
