import 'dart:convert';
import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';

import '../models/business_models.dart';
import '../models/finance_models.dart';
import 'category_matching_engine.dart';
import 'product_matching_engine.dart';
import 'import_repair_engine.dart';

const finBizImportHeaders = <String, List<String>>{
  'Profil_Usaha': [
    'nama_usaha',
    'kategori_usaha',
    'subkategori_usaha',
    'jenis_usaha_khusus',
    'aktifkan_stok',
  ],
  'Kategori': ['nama_kategori', 'jenis'],
  'Produk': [
    'nama_produk',
    'kategori_produk',
    'sku',
    'satuan',
    'harga_beli_atau_biaya_satuan',
    'harga_jual',
    'stok_awal',
    'batas_stok_menipis',
    'bahan_baku',
  ],
  'Resep_Produk': [
    'nama_produk_jadi',
    'nama_bahan_baku',
    'jumlah_bahan_per_1_unit_produk',
  ],
  'Aktivitas_Usaha': [
    'jenis_aktivitas',
    'nama_produk_atau_bahan',
    'jumlah',
    'harga_per_satuan_atau_jumlah_transaksi',
    'nama_kategori_transaksi',
    'metode_pembayaran',
    'tanggal_aktivitas',
    'barang_layak_dijual_kembali',
    'catatan',
  ],
  'Transaksi_Manual': [
    'jenis_transaksi',
    'judul',
    'jumlah',
    'nama_kategori',
    'deskripsi',
  ],
  'Hutang_Piutang': ['nama', 'kontak_dummy', 'jenis', 'jumlah'],
  'Target_Tabungan': ['nama_target', 'jumlah_target'],
  'Setoran_Tabungan': ['nama_target', 'jumlah_setoran'],
  'Anggaran': ['batas_anggaran', 'periode'],
};

const _operationLabels = <String, String>{
  'Penjualan produk': 'sale',
  'Pembelian barang/bahan': 'purchase',
  'Pendapatan jasa': 'service_income',
  'Biaya operasional': 'expense',
  'Retur penjualan': 'sales_return',
  'Retur pembelian': 'purchase_return',
  'Penyesuaian stok masuk': 'adjustment_in',
  'Penyesuaian stok keluar': 'adjustment_out',
  'Produksi': 'production',
};

const _paymentMethods = {'Tunai', 'Transfer bank', 'QRIS', 'Kartu', 'Lainnya'};

class ExcelImportRow {
  const ExcelImportRow({
    required this.sheet,
    required this.rowNumber,
    required this.values,
    this.errors = const [],
    this.warnings = const [],
  });

  final String sheet;
  final int rowNumber;
  final Map<String, Object?> values;
  final List<String> errors;
  final List<String> warnings;

  bool get isValid => errors.isEmpty;
}

class ExcelImportWorkbook {
  const ExcelImportWorkbook({required this.rows, required this.fileErrors});

  final Map<String, List<ExcelImportRow>> rows;
  final List<String> fileErrors;

  int get totalRows =>
      rows.values.fold(0, (total, sheet) => total + sheet.length);
  int get validRows => rows.values.fold(
    0,
    (total, sheet) => total + sheet.where((row) => row.isValid).length,
  );
  int get invalidRows => totalRows - validRows;
  int get warningRows => rows.values.fold(
    0,
    (total, sheet) =>
        total + sheet.where((row) => row.warnings.isNotEmpty).length,
  );
  bool get canImport => fileErrors.isEmpty && totalRows > 0 && invalidRows == 0;

  Iterable<ExcelImportRow> rowsFor(String sheet) =>
      rows[sheet] ?? const <ExcelImportRow>[];
}

class SmartImportSheetPreview {
  const SmartImportSheetPreview({
    required this.sheet,
    required this.total,
    required this.autoFixed,
    required this.autoMatched,
    required this.needReview,
    required this.fatalErrors,
  });

  final String sheet;
  final int total;
  final int autoFixed;
  final int autoMatched;
  final int needReview;
  final int fatalErrors;

  Map<String, dynamic> toJson() => {
    'sheet': sheet,
    'total': total,
    'auto_fixed': autoFixed,
    'auto_matched': autoMatched,
    'need_review': needReview,
    'fatal_errors': fatalErrors,
  };

  factory SmartImportSheetPreview.fromJson(Map<String, dynamic> json) =>
      SmartImportSheetPreview(
        sheet: json['sheet'] as String? ?? '',
        total: (json['total'] as num? ?? 0).toInt(),
        autoFixed: (json['auto_fixed'] as num? ?? 0).toInt(),
        autoMatched: (json['auto_matched'] as num? ?? 0).toInt(),
        needReview: (json['need_review'] as num? ?? 0).toInt(),
        fatalErrors: (json['fatal_errors'] as num? ?? 0).toInt(),
      );
}

class SmartImportPreview {
  const SmartImportPreview({
    required this.fileName,
    required this.fileHash,
    required this.totalData,
    required this.autoFixed,
    required this.autoMatched,
    required this.needReview,
    required this.fatalErrors,
    required this.sheets,
  });

  final String fileName;
  final String fileHash;
  final int totalData;
  final int autoFixed;
  final int autoMatched;
  final int needReview;
  final int fatalErrors;
  final List<SmartImportSheetPreview> sheets;

  bool get canImport => fatalErrors == 0 && totalData > 0;

  Map<String, dynamic> toJson() => {
    'file_name': fileName,
    'file_hash': fileHash,
    'total_data': totalData,
    'auto_fixed': autoFixed,
    'auto_matched': autoMatched,
    'need_review': needReview,
    'fatal_errors': fatalErrors,
    'can_import': canImport,
    'sheets': sheets.map((sheet) => sheet.toJson()).toList(),
  };

  factory SmartImportPreview.fromJson(Map<String, dynamic> json) =>
      SmartImportPreview(
        fileName: json['file_name'] as String? ?? '',
        fileHash: json['file_hash'] as String? ?? '',
        totalData: (json['total_data'] as num? ?? 0).toInt(),
        autoFixed: (json['auto_fixed'] as num? ?? 0).toInt(),
        autoMatched: (json['auto_matched'] as num? ?? 0).toInt(),
        needReview: (json['need_review'] as num? ?? 0).toInt(),
        fatalErrors: (json['fatal_errors'] as num? ?? 0).toInt(),
        sheets: (json['sheets'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map(
              (row) => SmartImportSheetPreview.fromJson(
                Map<String, dynamic>.from(row),
              ),
            )
            .toList(),
      );
}

class ExcelImportService {
  ExcelImportWorkbook repairWorkbook(ExcelImportWorkbook workbook) {
    if (workbook.fileErrors.isNotEmpty) return workbook;

    final repaired = <String, List<ExcelImportRow>>{};
    final repairEngine = ImportRepairEngine();
    for (final entry in workbook.rows.entries) {
      repaired[entry.key] = [
        for (final row in entry.value)
          () {
            final repairedValues = <String, Object?>{};
            final repairWarnings = <String>[];
            for (final valueEntry in row.values.entries) {
              repairedValues[valueEntry.key] = repairEngine.repairText(
                sheet: row.sheet,
                field: valueEntry.key,
                value: valueEntry.value,
              );
              final repair = repairEngine.repair(
                sheet: row.sheet,
                rowNumber: row.rowNumber,
                field: valueEntry.key,
                value: valueEntry.value,
              );
              if (repair != null) {
                repairWarnings.add(
                  '${repair.field}: diperbaiki otomatis '
                  '"${repair.originalValue}" → "${repair.repairedValue}".',
                );
              }
            }
            return ExcelImportRow(
              sheet: row.sheet,
              rowNumber: row.rowNumber,
              values: repairedValues,
              errors: row.errors,
              warnings: [...row.warnings, ...repairWarnings],
            );
          }(),
      ];
    }
    return ExcelImportWorkbook(rows: repaired, fileErrors: workbook.fileErrors);
  }

  SmartImportPreview createPreview({
    required ExcelImportWorkbook workbook,
    required String fileName,
    required String fileHash,
  }) {
    var autoFixed = 0;
    var autoMatched = 0;
    var needReview = 0;
    var fatalErrors = workbook.fileErrors.length;
    final sheets = <SmartImportSheetPreview>[];

    for (final entry in workbook.rows.entries) {
      var sheetAutoFixed = 0;
      var sheetAutoMatched = 0;
      var sheetNeedReview = 0;
      var sheetFatalErrors = 0;

      for (final row in entry.value) {
        final repairWarnings = row.warnings
            .where((warning) => warning.contains('diperbaiki otomatis'))
            .length;
        final matchWarnings = row.warnings
            .where(
              (warning) =>
                  warning.contains('Kemungkinan cocok') ||
                  warning.contains('Nama mirip kategori'),
            )
            .length;
        final reviewWarnings = row.warnings
            .where(
              (warning) =>
                  warning.contains('ambigu') ||
                  warning.contains('Konflik') ||
                  (!warning.contains('diperbaiki otomatis') &&
                      !warning.contains('Kemungkinan cocok') &&
                      !warning.contains('Nama mirip kategori')),
            )
            .length;

        sheetAutoFixed += repairWarnings;
        sheetAutoMatched += matchWarnings;
        sheetNeedReview += reviewWarnings;
        sheetFatalErrors += row.errors.length;

        autoFixed += repairWarnings;
        autoMatched += matchWarnings;
        needReview += reviewWarnings;
        fatalErrors += row.errors.length;
      }

      sheets.add(
        SmartImportSheetPreview(
          sheet: entry.key,
          total: entry.value.length,
          autoFixed: sheetAutoFixed,
          autoMatched: sheetAutoMatched,
          needReview: sheetNeedReview,
          fatalErrors: sheetFatalErrors,
        ),
      );
    }

    return SmartImportPreview(
      fileName: fileName,
      fileHash: fileHash,
      totalData: workbook.totalRows,
      autoFixed: autoFixed,
      autoMatched: autoMatched,
      needReview: needReview,
      fatalErrors: fatalErrors,
      sheets: sheets,
    );
  }

  ExcelImportWorkbook parse(Uint8List bytes) {
    if (bytes.isEmpty) {
      return const ExcelImportWorkbook(
        rows: {},
        fileErrors: ['Berkas Excel kosong atau tidak dapat dibaca.'],
      );
    }

    final Excel workbook;
    try {
      workbook = Excel.decodeBytes(bytes);
    } on ExcelException catch (error) {
      return ExcelImportWorkbook(
        rows: const {},
        fileErrors: [
          'Berkas bukan workbook .xlsx yang valid: ${error.message}',
        ],
      );
    }
    final parsed = <String, List<ExcelImportRow>>{};
    final fileErrors = <String>[];
    final sheetNames = workbook.tables.keys.toSet();
    final unknownSheets = sheetNames.difference(
      finBizImportHeaders.keys.toSet(),
    );
    if (unknownSheets.isNotEmpty) {
      fileErrors.add('Sheet tidak dikenal: ${unknownSheets.join(', ')}.');
    }

    for (final entry in finBizImportHeaders.entries) {
      if (!sheetNames.contains(entry.key)) {
        fileErrors.add('Sheet wajib "${entry.key}" tidak ditemukan.');
        continue;
      }

      final sheet = workbook.tables[entry.key]!;
      if (sheet.rows.isEmpty) {
        fileErrors.add('Sheet "${entry.key}" tidak memiliki baris header.');
        continue;
      }

      final headers = sheet.rows.first.map(_cellText).toList();
      final normalizedHeaders = <String, int>{};
      for (var index = 0; index < headers.length; index++) {
        final header = _normalizeHeader(headers[index]);
        if (header.isEmpty) continue;
        if (normalizedHeaders.containsKey(header)) {
          fileErrors.add(
            'Sheet "${entry.key}" memiliki header duplikat "${headers[index]}".',
          );
        } else {
          normalizedHeaders[header] = index;
        }
      }

      final expectedHeaders = entry.value.map(_normalizeHeader).toSet();
      final missingHeaders = expectedHeaders
          .where((header) => !normalizedHeaders.containsKey(header))
          .toList();
      final extraHeaders = normalizedHeaders.keys
          .where((header) => !expectedHeaders.contains(header))
          .toList();
      if (missingHeaders.isNotEmpty || extraHeaders.isNotEmpty) {
        if (missingHeaders.isNotEmpty) {
          fileErrors.add(
            'Sheet "${entry.key}": header wajib tidak ada: ${missingHeaders.join(', ')}.',
          );
        }
        if (extraHeaders.isNotEmpty) {
          fileErrors.add(
            'Sheet "${entry.key}": header tidak dikenal: ${extraHeaders.join(', ')}.',
          );
        }
        continue;
      }

      final rows = <ExcelImportRow>[];
      for (var index = 1; index < sheet.rows.length; index++) {
        final cells = sheet.rows[index];
        if (cells.every((cell) => _cellText(cell).trim().isEmpty)) continue;
        final values = <String, Object?>{};
        for (final header in entry.value) {
          final cellIndex = normalizedHeaders[_normalizeHeader(header)]!;
          values[header] = _cellValue(
            cellIndex < cells.length ? cells[cellIndex] : null,
          );
        }
        rows.add(
          ExcelImportRow(
            sheet: entry.key,
            rowNumber: index + 1,
            values: values,
          ),
        );
      }
      parsed[entry.key] = rows;
    }

    return ExcelImportWorkbook(rows: parsed, fileErrors: fileErrors);
  }

  ExcelImportWorkbook validate(
    ExcelImportWorkbook workbook, {
    required BusinessProfile currentProfile,
    required List<FinanceCategory> existingCategories,
    required List<BusinessProduct> existingProducts,
    required List<SavingsTarget> existingSavings,
  }) {
    if (workbook.fileErrors.isNotEmpty) return workbook;

    final source = workbook.rows;
    final result = <String, List<ExcelImportRow>>{};
    for (final entry in source.entries) {
      result[entry.key] = [for (final row in entry.value) _validateRow(row)];
    }

    final profiles = result['Profil_Usaha']!;
    if (profiles.length > 1) {
      for (final row in profiles.skip(1)) {
        _error(result, row, 'nama_usaha', 'Hanya boleh ada satu profil usaha.');
      }
    }
    final importedProfile = profiles.firstOrNull;
    final businessProfile = _profileFromRow(importedProfile) ?? currentProfile;
    _validateProfile(importedProfile, businessProfile, result);

    final categoriesByName = <String, String>{};
    for (final category in existingCategories) {
      categoriesByName[_categoryCanonicalKey(category.name)] =
          category.isExpense ? 'Pengeluaran' : 'Pemasukan';
    }
    for (final name in businessProfile.template.incomeCategories) {
      categoriesByName.putIfAbsent(
        _categoryCanonicalKey(name),
        () => 'Pemasukan',
      );
    }
    for (final name in businessProfile.template.expenseCategories) {
      categoriesByName.putIfAbsent(
        _categoryCanonicalKey(name),
        () => 'Pengeluaran',
      );
    }
    final categoryTargets = <CategoryMatchTarget>[
      for (final category in existingCategories)
        CategoryMatchTarget(
          id: category.id,
          name: category.name,
          isExpense: category.isExpense,
        ),
    ];
    final categoryMatcher = CategoryMatchingEngine();
    for (final row in result['Kategori']!) {
      final name = _text(row, 'nama_kategori');
      final type = _text(row, 'jenis');
      if (name.isEmpty) _error(result, row, 'nama_kategori', 'Wajib diisi.');
      if (type != 'Pemasukan' && type != 'Pengeluaran') {
        _error(result, row, 'jenis', 'Isi Pemasukan atau Pengeluaran.');
      }
      final key = _categoryCanonicalKey(name);
      final previous = categoriesByName[key];
      if (name.isNotEmpty && previous != null && previous != type) {
        _error(
          result,
          row,
          'nama_kategori',
          'Nama kategori sudah digunakan untuk jenis berbeda.',
        );
      } else if (name.isNotEmpty && previous == type) {
        _warning(
          result,
          row,
          'nama_kategori',
          'Kategori sudah ada dan akan digunakan kembali.',
        );
      } else if (name.isNotEmpty) {
        final isExpense = type == 'Pengeluaran';
        final match = categoryMatcher.matchCategory(
          name,
          categoryTargets,
          isExpense: isExpense,
        );
        final best = match.candidates.firstOrNull;
        if (best != null && best.confidence >= 0.72) {
          categoriesByName[_categoryCanonicalKey(best.target.name)] = type;
          if (best.target.name != name) {
            _warning(
              result,
              row,
              'nama_kategori',
              'Nama mirip kategori "${best.target.name}" '
                  '(keyakinan ${(best.confidence * 100).toStringAsFixed(0)}%) '
                  'dan akan dipetakan ke kategori tersebut.',
            );
          }
        } else {
          categoriesByName[key] = type;
        }
      }
    }

    final productRows = result['Produk']!;
    final productByName = <String, ({bool raw, String unit, String? sku})>{
      for (final product in existingProducts)
        _key(product.name): (
          raw: product.isRawMaterial,
          unit: product.unit,
          sku: product.sku,
        ),
    };
    final productTargets = existingProducts
        .map(
          (product) => ProductMatchTarget(
            id: product.id,
            name: product.name,
            sku: product.sku,
            unit: product.unit,
            isRawMaterial: product.isRawMaterial,
          ),
        )
        .toList();
    final productMatcher = ProductMatchingService();
    final skus = <String>{};
    for (final product in existingProducts) {
      if (product.sku.trim().isNotEmpty) skus.add(_key(product.sku));
      productByName.putIfAbsent(
        ProductNormalization.canonical(product.name),
        () =>
            (raw: product.isRawMaterial, unit: product.unit, sku: product.sku),
      );
    }
    final units = businessProfile.template.units.toSet();
    if (!businessProfile.stockEnabled && productRows.isNotEmpty) {
      for (final row in productRows) {
        _error(
          result,
          row,
          'nama_produk',
          'Aktifkan manajemen stok pada profil usaha untuk mengimpor produk.',
        );
      }
    }
    final workbookProductNames = <String>{};
    for (final row in productRows) {
      final name = _text(row, 'nama_produk');
      final unit = _text(row, 'satuan');
      final sku = _text(row, 'sku');
      final raw = _boolean(row, 'bahan_baku', result);
      for (final field in [
        'harga_beli_atau_biaya_satuan',
        'harga_jual',
        'stok_awal',
        'batas_stok_menipis',
      ]) {
        final value = _number(row, field, result, required: true);
        if (value != null && value < 0) {
          _error(result, row, field, 'Tidak boleh bernilai negatif.');
        }
      }
      if (name.isEmpty) _error(result, row, 'nama_produk', 'Wajib diisi.');
      if (!units.contains(unit)) {
        _error(
          result,
          row,
          'satuan',
          'Satuan tidak tersedia pada template usaha ini.',
        );
      }
      final match = productMatcher.matchProduct(
        rawName: name,
        rawSku: sku,
        targets: productTargets,
        isRawMaterial: raw,
        unit: unit,
      );
      if (sku.isNotEmpty && !skus.add(_key(sku))) {
        final existingProduct = existingProducts
            .where((product) => _key(product.sku) == _key(sku))
            .firstOrNull;
        if (existingProduct != null &&
            _key(existingProduct.name) != _key(name)) {
          _error(result, row, 'sku', 'SKU sudah digunakan oleh produk lain.');
        } else {
          _error(result, row, 'sku', 'SKU duplikat di dalam workbook.');
        }
      }
      if (match.bestCandidate != null &&
          match.bestCandidate!.confidence >= 0.68 &&
          !match.isAmbiguous) {
        _warning(
          result,
          row,
          'nama_produk',
          'Kemungkinan cocok dengan "${match.bestCandidate!.target.name}" '
              '(${(match.bestCandidate!.confidence * 100).toStringAsFixed(0)}%, '
              '${match.bestCandidate!.kind.name}).',
        );
      }
      if (match.isAmbiguous) {
        final names = match.candidates
            .take(3)
            .map((candidate) => candidate.target.name)
            .join(', ');
        _warning(
          result,
          row,
          'nama_produk',
          'Nama ambigu; kandidat terdekat: $names.',
        );
      }
      for (final conflict in match.conflicts) {
        if (conflict.kind ==
                ProductMatchConflictKind.skuOwnedByAnotherProduct ||
            conflict.kind ==
                ProductMatchConflictKind.nameOwnedByAnotherProduct ||
            conflict.kind == ProductMatchConflictKind.rawMaterialMismatch ||
            conflict.kind == ProductMatchConflictKind.unitMismatch ||
            conflict.kind == ProductMatchConflictKind.ambiguousCandidates) {
          _warning(result, row, 'nama_produk', conflict.message);
        }
      }
      if (name.isNotEmpty) {
        if (!workbookProductNames.add(_key(name))) {
          _error(
            result,
            row,
            'nama_produk',
            'Nama produk harus unik agar relasi aktivitas dan resep tidak ambigu.',
          );
        }
        productByName[_key(name)] = (
          raw: raw ?? false,
          unit: unit,
          sku: sku.isEmpty ? null : sku,
        );
        productByName.putIfAbsent(
          ProductNormalization.canonical(name),
          () => (raw: raw ?? false, unit: unit, sku: sku.isEmpty ? null : sku),
        );
      }
    }

    for (final row in result['Resep_Produk']!) {
      final outputName = _text(row, 'nama_produk_jadi');
      final materialName = _text(row, 'nama_bahan_baku');
      final output =
          productByName[_key(outputName)] ??
          productByName[ProductNormalization.canonical(outputName)];
      final material =
          productByName[_key(materialName)] ??
          productByName[ProductNormalization.canonical(materialName)];
      if (output == null) {
        _error(result, row, 'nama_produk_jadi', 'Produk jadi tidak ditemukan.');
      } else if (output.raw) {
        _error(
          result,
          row,
          'nama_produk_jadi',
          'Produk jadi tidak boleh berupa bahan baku.',
        );
      }
      if (material == null) {
        _error(result, row, 'nama_bahan_baku', 'Bahan baku tidak ditemukan.');
      } else if (!material.raw) {
        _error(
          result,
          row,
          'nama_bahan_baku',
          'Produk yang dipilih bukan bahan baku.',
        );
      }
      final quantity = _number(
        row,
        'jumlah_bahan_per_1_unit_produk',
        result,
        required: true,
      );
      if (quantity != null && quantity <= 0) {
        _error(
          result,
          row,
          'jumlah_bahan_per_1_unit_produk',
          'Harus lebih dari nol.',
        );
      }
    }

    final targetNames = <String>{
      ...existingSavings.map((target) => _key(target.name)),
    };
    for (final row in result['Target_Tabungan']!) {
      final name = _text(row, 'nama_target');
      final amount = _number(row, 'jumlah_target', result, required: true);
      if (name.isEmpty) _error(result, row, 'nama_target', 'Wajib diisi.');
      if (amount != null && amount <= 0) {
        _error(result, row, 'jumlah_target', 'Harus lebih dari nol.');
      }
      if (name.isNotEmpty && !targetNames.add(_key(name))) {
        _warning(
          result,
          row,
          'nama_target',
          'Target sudah ada; setoran akan mengacu pada target tersebut.',
        );
      }
    }
    for (final row in result['Setoran_Tabungan']!) {
      final name = _text(row, 'nama_target');
      if (!targetNames.contains(_key(name))) {
        _error(result, row, 'nama_target', 'Target tabungan tidak ditemukan.');
      }
      final amount = _number(row, 'jumlah_setoran', result, required: true);
      if (amount != null && amount <= 0) {
        _error(result, row, 'jumlah_setoran', 'Harus lebih dari nol.');
      }
    }

    final knownProductNames = productByName.keys.toSet();
    for (final row in result['Aktivitas_Usaha']!) {
      final label = _text(row, 'jenis_aktivitas');
      final type = _operationLabels[label];
      if (type == null) {
        _error(
          result,
          row,
          'jenis_aktivitas',
          'Jenis aktivitas tidak dikenal.',
        );
        continue;
      }
      final needsProduct = type != 'service_income' && type != 'expense';
      final productName = _text(row, 'nama_produk_atau_bahan');
      if (needsProduct && !knownProductNames.contains(_key(productName))) {
        _error(
          result,
          row,
          'nama_produk_atau_bahan',
          'Produk atau bahan tidak ditemukan.',
        );
      }
      final quantity = _number(row, 'jumlah', result, required: needsProduct);
      if (needsProduct && quantity != null && quantity <= 0) {
        _error(result, row, 'jumlah', 'Harus lebih dari nol.');
      }
      final needsAmount = const {
        'sale',
        'purchase',
        'service_income',
        'expense',
        'sales_return',
        'purchase_return',
      }.contains(type);
      final amount = _number(
        row,
        'harga_per_satuan_atau_jumlah_transaksi',
        result,
        required: needsAmount,
      );
      if (needsAmount && amount != null && amount <= 0) {
        _error(
          result,
          row,
          'harga_per_satuan_atau_jumlah_transaksi',
          'Harus lebih dari nol.',
        );
      }
      final categoryName = _text(row, 'nama_kategori_transaksi');
      final categoryType = switch (type) {
        'sale' || 'service_income' || 'purchase_return' => 'Pemasukan',
        'purchase' || 'expense' || 'sales_return' => 'Pengeluaran',
        _ => null,
      };
      if (categoryType != null &&
          categoriesByName[_categoryCanonicalKey(categoryName)] !=
              categoryType) {
        _error(
          result,
          row,
          'nama_kategori_transaksi',
          'Kategori transaksi tidak sesuai jenis aktivitas.',
        );
      }
      final paymentMethod = _text(row, 'metode_pembayaran');
      if (needsAmount && !_paymentMethods.contains(paymentMethod)) {
        _error(
          result,
          row,
          'metode_pembayaran',
          'Metode pembayaran tidak dikenal.',
        );
      }
      if (_date(row, 'tanggal_aktivitas') == null) {
        _error(result, row, 'tanggal_aktivitas', 'Tanggal tidak valid.');
      }
      if (!businessProfile.stockEnabled && needsProduct) {
        _error(
          result,
          row,
          'nama_produk_atau_bahan',
          'Aktifkan manajemen stok untuk aktivitas produk.',
        );
      }
      if (type == 'sales_return' &&
          _boolean(row, 'barang_layak_dijual_kembali', result) == null) {
        _error(
          result,
          row,
          'barang_layak_dijual_kembali',
          'Isi TRUE atau FALSE untuk retur penjualan.',
        );
      }
    }

    for (final row in result['Transaksi_Manual']!) {
      final type = _text(row, 'jenis_transaksi');
      final categoryType =
          categoriesByName[_categoryCanonicalKey(_text(row, 'nama_kategori'))];
      if (type != 'Pemasukan' && type != 'Pengeluaran') {
        _error(
          result,
          row,
          'jenis_transaksi',
          'Isi Pemasukan atau Pengeluaran.',
        );
      }
      if (type != categoryType) {
        _error(
          result,
          row,
          'nama_kategori',
          'Kategori tidak sesuai jenis transaksi.',
        );
      }
      if (_text(row, 'judul').isEmpty) {
        _error(result, row, 'judul', 'Wajib diisi.');
      }
      final amount = _number(row, 'jumlah', result, required: true);
      if (amount != null && amount <= 0) {
        _error(result, row, 'jumlah', 'Harus lebih dari nol.');
      }
    }

    for (final row in result['Hutang_Piutang']!) {
      if (_text(row, 'nama').isEmpty) {
        _error(result, row, 'nama', 'Wajib diisi.');
      }
      if (!const {'Hutang', 'Piutang'}.contains(_text(row, 'jenis'))) {
        _error(result, row, 'jenis', 'Isi Hutang atau Piutang.');
      }
      final amount = _number(row, 'jumlah', result, required: true);
      if (amount != null && amount <= 0) {
        _error(result, row, 'jumlah', 'Harus lebih dari nol.');
      }
    }

    for (final row in result['Anggaran']!) {
      final amount = _number(row, 'batas_anggaran', result, required: true);
      if (amount != null && amount <= 0) {
        _error(result, row, 'batas_anggaran', 'Harus lebih dari nol.');
      }
      if (!const {
        'Mingguan',
        'Bulanan',
        'Tahunan',
      }.contains(_text(row, 'periode'))) {
        _error(result, row, 'periode', 'Isi Mingguan, Bulanan, atau Tahunan.');
      }
    }

    return ExcelImportWorkbook(rows: result, fileErrors: workbook.fileErrors);
  }

  Excel _createTemplate() {
    final workbook = Excel.createExcel();
    final defaultSheet = workbook.tables.keys.first;
    workbook.rename(defaultSheet, finBizImportHeaders.keys.first);
    for (final entry in finBizImportHeaders.entries) {
      final sheet = workbook[entry.key];
      sheet.appendRow(entry.value.map(TextCellValue.new).toList());
    }
    return workbook;
  }

  Uint8List createTemplateBytes() {
    final bytes = _createTemplate().save();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Template Excel gagal dibuat.');
    }
    return Uint8List.fromList(bytes);
  }

  String textValue(ExcelImportRow row, String field) => _text(row, field);

  double numberValue(ExcelImportRow row, String field) {
    final value = row.values[field];
    final parsed = value is IntCellValue
        ? value.value.toDouble()
        : value is DoubleCellValue
        ? value.value
        : double.tryParse(
            _text(row, field).replaceAll('Rp', '').replaceAll(',', '').trim(),
          );
    if (parsed == null || !parsed.isFinite) {
      throw FormatException('Nilai angka tidak valid: $field.');
    }
    return parsed;
  }

  bool booleanValue(ExcelImportRow row, String field) {
    final value = row.values[field];
    if (value is BoolCellValue) return value.value;
    return switch (_text(row, field).toLowerCase()) {
      'true' || '1' || 'ya' => true,
      'false' || '0' || 'tidak' => false,
      _ => throw FormatException('Nilai boolean tidak valid: $field.'),
    };
  }

  DateTime dateValue(ExcelImportRow row, String field) {
    final date = _date(row, field);
    if (date == null) throw FormatException('Tanggal tidak valid: $field.');
    return date;
  }

  String? operationKey(String label) => _operationLabels[label];

  BusinessProfile? profileValue(ExcelImportWorkbook workbook) =>
      _profileFromRow(workbook.rowsFor('Profil_Usaha').firstOrNull);

  String canonicalRow(ExcelImportRow row) {
    final values = <String, Object?>{};
    for (final entry in row.values.entries) {
      final value = entry.value;
      values[entry.key] = switch (value) {
        TextCellValue() => value.value.text ?? '',
        BoolCellValue() => value.value,
        IntCellValue() => value.value,
        DoubleCellValue() => value.value,
        DateCellValue() => value.toString(),
        FormulaCellValue() => value.cachedValue ?? value.formula,
        null => '',
        _ => value.toString(),
      };
    }
    return '${row.sheet}:${jsonEncode(values)}';
  }

  ExcelImportRow _validateRow(ExcelImportRow row) {
    final errors = <String>[];
    for (final entry in row.values.entries) {
      if (entry.value is CellErrorValue) {
        errors.add('${entry.key}: sel Excel berisi error.');
      } else if (entry.value is FormulaCellValue &&
          (entry.value! as FormulaCellValue).cachedValue == null) {
        errors.add('${entry.key}: rumus Excel belum memiliki nilai hasil.');
      }
    }
    return ExcelImportRow(
      sheet: row.sheet,
      rowNumber: row.rowNumber,
      values: row.values,
      errors: errors,
      warnings: row.warnings,
    );
  }

  void _validateProfile(
    ExcelImportRow? row,
    BusinessProfile profile,
    Map<String, List<ExcelImportRow>> rows,
  ) {
    if (row == null) return;
    final category = businessCategoryOptions
        .where((item) => item.label == _text(row, 'kategori_usaha'))
        .firstOrNull;
    if (category == null) {
      _error(rows, row, 'kategori_usaha', 'Kategori usaha tidak dikenal.');
      return;
    }
    if (!category.subcategories.contains(_text(row, 'subkategori_usaha'))) {
      _error(
        rows,
        row,
        'subkategori_usaha',
        'Subkategori tidak cocok dengan kategori usaha.',
      );
    }
    if (_text(row, 'nama_usaha').isEmpty) {
      _error(rows, row, 'nama_usaha', 'Wajib diisi.');
    }
    if (_boolean(row, 'aktifkan_stok', rows) == null) {
      _error(rows, row, 'aktifkan_stok', 'Isi TRUE atau FALSE.');
    }
    if (category.id == 'other' && _text(row, 'jenis_usaha_khusus').isEmpty) {
      _error(
        rows,
        row,
        'jenis_usaha_khusus',
        'Wajib diisi untuk kategori Lainnya.',
      );
    }
  }

  BusinessProfile? _profileFromRow(ExcelImportRow? row) {
    if (row == null) return null;
    final category = businessCategoryOptions
        .where((item) => item.label == _text(row, 'kategori_usaha'))
        .firstOrNull;
    if (category == null) return null;
    return BusinessProfile(
      businessName: _text(row, 'nama_usaha'),
      categoryId: category.id,
      subcategory: _text(row, 'subkategori_usaha'),
      customCategory: _text(row, 'jenis_usaha_khusus'),
      stockEnabled: _boolean(row, 'aktifkan_stok', const {}) ?? false,
    );
  }

  String _cellText(Data? cell) {
    final value = cell?.value;
    if (value == null) return '';
    if (value is TextCellValue) return value.value.text ?? '';
    if (value is FormulaCellValue) return value.cachedValue ?? value.formula;
    return value.toString();
  }

  Object? _cellValue(Data? cell) {
    final value = cell?.value;
    if (value is TextCellValue) return value.value.text ?? '';
    if (value is FormulaCellValue) return value;
    return value;
  }

  String _normalizeHeader(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

  String _key(String value) => value.trim().toLowerCase();

  String _categoryCanonicalKey(String value) =>
      CategoryNormalization.canonical(value);

  String _text(ExcelImportRow row, String field) {
    final value = row.values[field];
    if (value is TextCellValue) return value.value.text?.trim() ?? '';
    if (value is FormulaCellValue) return value.cachedValue?.trim() ?? '';
    return value?.toString().trim() ?? '';
  }

  double? _number(
    ExcelImportRow row,
    String field,
    Map<String, List<ExcelImportRow>> rows, {
    required bool required,
  }) {
    final value = row.values[field];
    if (value == null || _text(row, field).isEmpty) {
      if (required) _error(rows, row, field, 'Wajib diisi dengan angka.');
      return null;
    }
    final parsed = value is IntCellValue
        ? value.value.toDouble()
        : value is DoubleCellValue
        ? value.value
        : double.tryParse(
            _text(row, field).replaceAll('Rp', '').replaceAll(',', '').trim(),
          );
    if (parsed == null || !parsed.isFinite) {
      _error(rows, row, field, 'Nilai harus berupa angka yang valid.');
      return null;
    }
    return parsed;
  }

  bool? _boolean(
    ExcelImportRow row,
    String field,
    Map<String, List<ExcelImportRow>> rows,
  ) {
    final value = row.values[field];
    if (value is BoolCellValue) return value.value;
    final text = _text(row, field).toLowerCase();
    if (text == 'true' || text == '1' || text == 'ya') return true;
    if (text == 'false' || text == '0' || text == 'tidak') return false;
    if (text.isNotEmpty) _error(rows, row, field, 'Isi TRUE atau FALSE.');
    return null;
  }

  DateTime? _date(ExcelImportRow row, String field) {
    final value = row.values[field];
    if (value is DateCellValue) return value.asDateTimeLocal();
    if (value is IntCellValue || value is DoubleCellValue) {
      final serial = value is IntCellValue
          ? value.value.toDouble()
          : (value as DoubleCellValue).value;
      if (serial < 1 || serial > 2958465) return null;
      return DateTime.utc(1899, 12, 30).add(
        Duration(milliseconds: (serial * Duration.millisecondsPerDay).round()),
      );
    }
    return DateTime.tryParse(_text(row, field));
  }

  void _error(
    Map<String, List<ExcelImportRow>> rows,
    ExcelImportRow row,
    String field,
    String message,
  ) {
    final current = _currentRow(rows, row);
    _replaceRow(
      rows,
      current,
      ExcelImportRow(
        sheet: current.sheet,
        rowNumber: current.rowNumber,
        values: current.values,
        errors: [...current.errors, '$field: $message'],
        warnings: current.warnings,
      ),
    );
  }

  void _warning(
    Map<String, List<ExcelImportRow>> rows,
    ExcelImportRow row,
    String field,
    String message,
  ) {
    final current = _currentRow(rows, row);
    _replaceRow(
      rows,
      current,
      ExcelImportRow(
        sheet: current.sheet,
        rowNumber: current.rowNumber,
        values: current.values,
        errors: current.errors,
        warnings: [...current.warnings, '$field: $message'],
      ),
    );
  }

  ExcelImportRow _currentRow(
    Map<String, List<ExcelImportRow>> rows,
    ExcelImportRow row,
  ) => rows[row.sheet]!.firstWhere((item) => item.rowNumber == row.rowNumber);

  void _replaceRow(
    Map<String, List<ExcelImportRow>> rows,
    ExcelImportRow original,
    ExcelImportRow updated,
  ) {
    final sheet = rows[original.sheet]!;
    final index = sheet.indexWhere(
      (row) => row.rowNumber == original.rowNumber,
    );
    if (index >= 0) sheet[index] = updated;
  }
}
