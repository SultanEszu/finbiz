import 'dart:math';

enum ImportRepairConfidence { exact, alias, fuzzy }

class ImportRepair {
  const ImportRepair({
    required this.sheet,
    required this.rowNumber,
    required this.field,
    required this.originalValue,
    required this.repairedValue,
    required this.confidence,
  });

  final String sheet;
  final int rowNumber;
  final String field;
  final String originalValue;
  final String repairedValue;
  final ImportRepairConfidence confidence;
}

abstract interface class ImportFieldRepair {
  Object? repairText({
    required String sheet,
    required String field,
    required Object? value,
  });

  ImportRepair? repair({
    required String sheet,
    required int rowNumber,
    required String field,
    required Object? value,
  });
}

class ImportRepairEngine implements ImportFieldRepair {
  ImportRepairEngine({this.fuzzyThreshold = 0.82});

  final double fuzzyThreshold;

  static const _paymentAliases = <String, String>{
    'tunai': 'Tunai',
    'cash': 'Tunai',
    'uang tunai': 'Tunai',
    'tunayy': 'Tunai',
    'transfer bank': 'Transfer bank',
    'transfer': 'Transfer bank',
    'bank transfer': 'Transfer bank',
    'tranfer': 'Transfer bank',
    'tranfer bank': 'Transfer bank',
    'qris': 'QRIS',
    'qriss': 'QRIS',
    'qris transfer': 'QRIS',
    'kartu': 'Kartu',
    'card': 'Kartu',
    'lainnya': 'Lainnya',
    'lain lain': 'Lainnya',
  };

  static const _operationAliases = <String, String>{
    'penjualan produk': 'Penjualan produk',
    'jual produk': 'Penjualan produk',
    'penjualan': 'Penjualan produk',
    'pembelian barang bahan': 'Pembelian barang/bahan',
    'pembelian barang': 'Pembelian barang/bahan',
    'pembelian bahan': 'Pembelian barang/bahan',
    'pendapatan jasa': 'Pendapatan jasa',
    'jasa': 'Pendapatan jasa',
    'pendapatan layanan': 'Pendapatan jasa',
    'biaya operasional': 'Biaya operasional',
    'operasional': 'Biaya operasional',
    'biaya': 'Biaya operasional',
    'retur penjualan': 'Retur penjualan',
    'retur jual': 'Retur penjualan',
    'retur pembelian': 'Retur pembelian',
    'retur beli': 'Retur pembelian',
    'penyesuaian stok masuk': 'Penyesuaian stok masuk',
    'stok masuk': 'Penyesuaian stok masuk',
    'penyesuaian stok keluar': 'Penyesuaian stok keluar',
    'stok keluar': 'Penyesuaian stok keluar',
    'produksi': 'Produksi',
  };

  static const _transactionTypeAliases = <String, String>{
    'pemasukan': 'Pemasukan',
    'pendapatan': 'Pemasukan',
    'income': 'Pemasukan',
    'masuk': 'Pemasukan',
    'pengeluaran': 'Pengeluaran',
    'pengeluaran biaya': 'Pengeluaran',
    'biaya': 'Pengeluaran',
    'expense': 'Pengeluaran',
    'keluar': 'Pengeluaran',
  };

  static const _debtAliases = <String, String>{
    'hutang': 'Hutang',
    'utang': 'Hutang',
    'payable': 'Hutang',
    'piutang': 'Piutang',
    'receivable': 'Piutang',
  };

  static const _periodAliases = <String, String>{
    'mingguan': 'Mingguan',
    'minggu': 'Mingguan',
    'weekly': 'Mingguan',
    'bulanan': 'Bulanan',
    'bulan': 'Bulanan',
    'monthly': 'Bulanan',
    'tahunan': 'Tahunan',
    'tahun': 'Tahunan',
    'yearly': 'Tahunan',
  };

  static const _booleanAliases = <String, bool>{
    'true': true,
    't': true,
    '1': true,
    'ya': true,
    'y': true,
    'yes': true,
    'aktif': true,
    'false': false,
    'f': false,
    '0': false,
    'tidak': false,
    'n': false,
    'no': false,
    'nonaktif': false,
  };

  String normalizeText(String value) => value
      .trim()
      .replaceAll('\u00a0', ' ')
      .replaceAll(RegExp(r'[‐‑‒–—]'), '-')
      .replaceAll(RegExp(r'[“”"]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .toLowerCase();

  String normalizeName(String value) =>
      normalizeText(value)
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ');

  Object? normalizeNumber(Object? value) {
    if (value is num) return value;
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return value;
    var normalized = text.replaceAll(RegExp(r'[^\d,\.\-]'), '').trim();
    if (normalized.isEmpty) return value;

    final commaIndex = normalized.lastIndexOf(',');
    final dotIndex = normalized.lastIndexOf('.');
    if (commaIndex >= 0 && dotIndex >= 0) {
      normalized = commaIndex > dotIndex
          ? normalized.replaceAll('.', '').replaceAll(',', '.')
          : normalized.replaceAll(',', '');
    } else if (commaIndex >= 0) {
      final parts = normalized.split(',');
      if (parts.length == 2 && parts[1].length <= 2) {
        normalized = '${parts[0].replaceAll('.', '')}.${parts[1]}';
      } else {
        normalized = normalized.replaceAll(',', '');
      }
    } else if (dotIndex >= 0) {
      final parts = normalized.split('.');
      if (parts.length == 2 && parts[1].length <= 2) {
        // Keep decimal dot format.
      } else {
        normalized = normalized.replaceAll('.', '');
      }
    }

    final parsed = double.tryParse(normalized);
    return parsed;
  }

  String? normalizeDate(Object? value) {
    if (value is num) {
      final serial = value.toDouble();
      if (serial >= 1 && serial <= 2958465) {
        final date = DateTime.utc(
          1899,
          12,
          30,
        ).add(Duration(milliseconds: (serial * 86400000).round()));
        return date.toIso8601String().substring(0, 10);
      }
    }
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return null;

    final iso = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$');
    final dmy = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$');
    final isoMatch = iso.firstMatch(text);
    if (isoMatch != null) {
      final date = DateTime(
        int.parse(isoMatch.group(1)!),
        int.parse(isoMatch.group(2)!),
        int.parse(isoMatch.group(3)!),
      );
      if (_isValidDate(
        date,
        isoMatch.group(1)!,
        isoMatch.group(2)!,
        isoMatch.group(3)!,
      )) {
        return date.toIso8601String().substring(0, 10);
      }
    }
    final dmyMatch = dmy.firstMatch(text);
    if (dmyMatch != null) {
      final date = DateTime(
        int.parse(dmyMatch.group(3)!),
        int.parse(dmyMatch.group(2)!),
        int.parse(dmyMatch.group(1)!),
      );
      if (_isValidDate(
        date,
        dmyMatch.group(3)!,
        dmyMatch.group(2)!,
        dmyMatch.group(1)!,
      )) {
        return date.toIso8601String().substring(0, 10);
      }
    }
    return null;
  }

  bool _isValidDate(DateTime date, String year, String month, String day) =>
      date.year == int.parse(year) &&
      date.month == int.parse(month) &&
      date.day == int.parse(day);

  @override
  Object? repairText({
    required String sheet,
    required String field,
    required Object? value,
  }) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return value;

    if (field == 'metode_pembayaran') {
      final match = _matchAlias(text, _paymentAliases);
      return match?.value ?? text;
    }
    if (field == 'jenis_aktivitas') {
      final match = _matchAlias(text, _operationAliases);
      return match?.value ?? text;
    }
    if (field == 'jenis_transaksi') {
      final match = _matchAlias(text, _transactionTypeAliases);
      return match?.value ?? text;
    }
    if (field == 'jenis') {
      final match = _matchAlias(text, _debtAliases);
      return match?.value ?? text;
    }
    if (field == 'periode') {
      final match = _matchAlias(text, _periodAliases);
      return match?.value ?? text;
    }
    if (field == 'aktifkan_stok' ||
        field == 'barang_layak_dijual_kembali' ||
        field == 'bahan_baku') {
      final normalized = normalizeText(text);
      if (_booleanAliases.containsKey(normalized)) {
        return _booleanAliases[normalized];
      }
    }
    if (field == 'tanggal_aktivitas' || field.contains('tanggal')) {
      return normalizeDate(value) ?? text;
    }
    if (field.contains('jumlah') ||
        field.contains('harga') ||
        field.contains('batas') ||
        field.contains('stok') ||
        field.contains('target')) {
      return normalizeNumber(value) ?? text;
    }
    return text;
  }

  @override
  ImportRepair? repair({
    required String sheet,
    required int rowNumber,
    required String field,
    required Object? value,
  }) {
    if (value == null) return null;
    final original = value.toString().trim();
    if (original.isEmpty) return null;

    final repaired = repairText(sheet: sheet, field: field, value: value);
    final originalText = original;
    final repairedText = repaired is bool
        ? (repaired ? 'true' : 'false')
        : repaired?.toString().trim() ?? '';
    if (repairedText.isEmpty ||
        repairedText.toLowerCase() == originalText.toLowerCase()) {
      return null;
    }

    return ImportRepair(
      sheet: sheet,
      rowNumber: rowNumber,
      field: field,
      originalValue: originalText,
      repairedValue: repairedText,
      confidence: _confidenceFor(sheet, field, originalText, repairedText),
    );
  }

  ImportRepairConfidence _confidenceFor(
    String sheet,
    String field,
    String original,
    String repaired,
  ) {
    final aliasMap = switch (field) {
      'metode_pembayaran' => _paymentAliases,
      'jenis_aktivitas' => _operationAliases,
      'jenis_transaksi' => _transactionTypeAliases,
      'jenis' => _debtAliases,
      'periode' => _periodAliases,
      _ => const <String, String>{},
    };
    final normalized = normalizeName(original);
    if (aliasMap.containsKey(normalized) && aliasMap[normalized] == repaired) {
      return ImportRepairConfidence.alias;
    }
    final similarity = _levenshteinSimilarity(
      normalized,
      normalizeName(repaired),
    );
    return similarity >= fuzzyThreshold
        ? ImportRepairConfidence.fuzzy
        : ImportRepairConfidence.alias;
  }

  _AliasMatch? _matchAlias(String value, Map<String, String> aliases) {
    final normalized = normalizeName(value);
    if (aliases[normalized] case final exact?) {
      return _AliasMatch(exact, ImportRepairConfidence.alias);
    }
    _AliasMatch? best;
    for (final entry in aliases.entries) {
      final similarity = _levenshteinSimilarity(
        normalized,
        normalizeName(entry.key),
      );
      if (similarity >= fuzzyThreshold &&
          (best == null || similarity > best.score)) {
        best = _AliasMatch(entry.value, ImportRepairConfidence.fuzzy);
        best = _AliasMatch.withScore(
          entry.value,
          ImportRepairConfidence.fuzzy,
          similarity,
        );
      }
    }
    return best;
  }

  static double _levenshteinSimilarity(String source, String candidate) {
    if (source == candidate) return 1;
    if (source.isEmpty || candidate.isEmpty) return 0;
    final distance = _levenshteinDistance(source, candidate);
    final maximum = max(source.length, candidate.length);
    return 1 - distance / maximum;
  }

  static int _levenshteinDistance(String source, String candidate) {
    if (source == candidate) return 0;
    if (source.isEmpty) return candidate.length;
    if (candidate.isEmpty) return source.length;

    var previous = List<int>.generate(candidate.length + 1, (index) => index);
    for (var i = 1; i <= source.length; i++) {
      final current = List<int>.filled(candidate.length + 1, 0);
      current[0] = i;
      for (var j = 1; j <= candidate.length; j++) {
        final substitutionCost = source[i - 1] == candidate[j - 1] ? 0 : 1;
        current[j] = [
          current[j - 1] + 1,
          previous[j] + 1,
          previous[j - 1] + substitutionCost,
        ].reduce(min);
      }
      previous = current;
    }
    return previous[candidate.length];
  }
}

class _AliasMatch {
  const _AliasMatch(this.value, this.confidence) : score = 1;

  const _AliasMatch.withScore(this.value, this.confidence, this.score);

  final String value;
  final ImportRepairConfidence confidence;
  final double score;
}
