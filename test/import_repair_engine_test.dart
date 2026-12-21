import 'package:flutter_test/flutter_test.dart';
import 'package:finbiz/data/services/import_repair_engine.dart';

void main() {
  final engine = ImportRepairEngine();

  group('ImportRepairEngine', () {
    test('normalizes whitespace and punctuation', () {
      expect(engine.normalizeText('  QRISS\u00a0  '), 'qriss');
      expect(engine.normalizeName('  QRISS  '), 'qriss');
    });

    test('repairs QRISS to QRIS', () {
      final repaired = engine.repairText(
        sheet: 'Aktivitas_Usaha',
        field: 'metode_pembayaran',
        value: 'QRISS',
      );

      expect(repaired, 'QRIS');
    });

    test('repairs Tranfer and alternate transfer spelling', () {
      expect(
        engine.repairText(
          sheet: 'Aktivitas_Usaha',
          field: 'metode_pembayaran',
          value: 'Tranfer',
        ),
        'Transfer bank',
      );
      expect(
        engine.repairText(
          sheet: 'Aktivitas_Usaha',
          field: 'metode_pembayaran',
          value: 'Transfer',
        ),
        'Transfer bank',
      );
    });

    test('repairs Tunayy to Tunai', () {
      final repaired = engine.repairText(
        sheet: 'Aktivitas_Usaha',
        field: 'metode_pembayaran',
        value: 'Tunayy',
      );

      expect(repaired, 'Tunai');
    });

    test('repairs transaction and debt enum aliases', () {
      expect(
        engine.repairText(
          sheet: 'Transaksi_Manual',
          field: 'jenis_transaksi',
          value: 'Income',
        ),
        'Pemasukan',
      );
      expect(
        engine.repairText(
          sheet: 'Hutang_Piutang',
          field: 'jenis',
          value: 'Utang',
        ),
        'Hutang',
      );
    });

    test('repairs operation and period aliases', () {
      expect(
        engine.repairText(
          sheet: 'Aktivitas_Usaha',
          field: 'jenis_aktivitas',
          value: 'Operasional',
        ),
        'Biaya operasional',
      );
      expect(
        engine.repairText(sheet: 'Anggaran', field: 'periode', value: 'Bulan'),
        'Bulanan',
      );
    });

    test('repairs boolean aliases', () {
      expect(
        engine.repairText(sheet: 'Produk', field: 'bahan_baku', value: 'Yes'),
        isTrue,
      );
      expect(
        engine.repairText(sheet: 'Produk', field: 'bahan_baku', value: 'Tidak'),
        isFalse,
      );
    });

    test('normalizes Indonesian and dot-decimal numbers', () {
      expect(engine.normalizeNumber('1.500.000'), 1500000);
      expect(engine.normalizeNumber('1.500,50'), 1500.5);
      expect(engine.normalizeNumber('1,500.50'), 1500.5);
    });

    test('normalizes DMY and ISO dates', () {
      expect(engine.normalizeDate('31/12/2025'), '2025-12-31');
      expect(engine.normalizeDate('2025-12-31'), '2025-12-31');
      expect(engine.normalizeDate('31/02/2025'), isNull);
    });

    test('creates repair audit record', () {
      final repair = engine.repair(
        sheet: 'Aktivitas_Usaha',
        rowNumber: 3,
        field: 'metode_pembayaran',
        value: 'QRISS',
      );

      expect(repair, isNotNull);
      expect(repair!.sheet, 'Aktivitas_Usaha');
      expect(repair.rowNumber, 3);
      expect(repair.field, 'metode_pembayaran');
      expect(repair.originalValue, 'QRISS');
      expect(repair.repairedValue, 'QRIS');
      expect(repair.confidence, ImportRepairConfidence.alias);
    });

    test('does not repair unrelated text', () {
      expect(
        engine.repairText(
          sheet: 'Produk',
          field: 'nama_produk',
          value: 'Ayam Potong',
        ),
        'Ayam Potong',
      );
    });
  });
}
