import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../services/api_client.dart';
import '../services/supabase_service.dart';
import '../models/finance_models.dart';
import '../models/business_models.dart';
import '../services/excel_import_service.dart';
import '../services/category_matching_engine.dart';
import '../services/product_matching_engine.dart';
import '../services/smart_import_orchestrator.dart';

class FinanceImportSummary {
  const FinanceImportSummary({
    required this.imported,
    required this.skipped,
    required this.failed,
  });

  final int imported;
  final int skipped;
  final int failed;
}

extension _FinanceImportHelpers on FinanceRepository {
  bool _skipKnownRow(
    ExcelImportRow row,
    ExcelImportService service,
    Set<String> seenRows,
  ) {
    final fingerprint = _rowFingerprint(row, service);
    if (!seenRows.add(fingerprint)) return true;
    return false;
  }

  String _rowFingerprint(ExcelImportRow row, ExcelImportService service) =>
      sha256.convert(utf8.encode(service.canonicalRow(row))).toString();

  FinanceCategory _categoryByName(String name) {
    final engine = CategoryMatchingEngine();
    final targets = _current.categories
        .map(
          (category) => CategoryMatchTarget(
            id: category.id,
            name: category.name,
            isExpense: category.isExpense,
          ),
        )
        .toList();
    final result = engine.matchCategory(name, targets);
    if (result.candidates.isEmpty ||
        result.candidates.first.confidence < engine.minimumConfidence) {
      throw StateError('Kategori "$name" tidak ditemukan setelah validasi.');
    }
    final best = result.candidates.first;
    final closeCandidates = result.candidates
        .where((candidate) => candidate.confidence >= best.confidence - 0.03)
        .toList();
    if (closeCandidates.length > 1 &&
        best.kind != CategoryMatchKind.exact &&
        best.kind != CategoryMatchKind.alias &&
        best.kind != CategoryMatchKind.caseInsensitive &&
        best.kind != CategoryMatchKind.canonical) {
      throw StateError(
        'Kategori "$name" ambigu: kandidat terdekat '
        '"${closeCandidates.map((candidate) => candidate.target.name).join('", "')}".',
      );
    }
    return _current.categories
            .where((category) => category.id == best.target.id)
            .firstOrNull ??
        (throw StateError(
          'Kategori "${best.target.name}" tidak ditemukan setelah validasi.',
        ));
  }

  BusinessProduct _productByName(
    String name, {
    String sku = '',
    String unit = '',
    bool? isRawMaterial,
  }) {
    final targets = _current.products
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
    final result = ProductMatchingService().matchProduct(
      rawName: name,
      rawSku: sku,
      targets: targets,
      isRawMaterial: isRawMaterial,
      unit: unit,
    );
    if (result.bestCandidate == null ||
        result.bestCandidate!.confidence < 0.68 ||
        result.isAmbiguous ||
        result.hasConflict) {
      throw StateError(
        'Produk "$name" tidak ditemukan atau hasil pemetaan ambigu '
        'setelah validasi.',
      );
    }
    final candidate = result.bestCandidate!;
    return _current.products
            .where((product) => product.id == candidate.target.id)
            .firstOrNull ??
        (throw StateError(
          'Produk "${candidate.target.name}" tidak ditemukan setelah validasi.',
        ));
  }

  bool _isDuplicate(
    ExcelImportRow row,
    ExcelImportService service,
    BusinessProfile currentProfile,
  ) {
    switch (row.sheet) {
      case 'Profil_Usaha':
        final imported = service.profileValue(
          ExcelImportWorkbook(
            rows: {
              'Profil_Usaha': [row],
            },
            fileErrors: const [],
          ),
        );
        return imported != null &&
            imported.businessName == currentProfile.businessName &&
            imported.categoryId == currentProfile.categoryId &&
            imported.subcategory == currentProfile.subcategory &&
            imported.customCategory == currentProfile.customCategory &&
            imported.stockEnabled == currentProfile.stockEnabled;
      case 'Transaksi_Manual':
        final title = service.textValue(row, 'judul');
        final amount = service.numberValue(row, 'jumlah');
        final description = service.textValue(row, 'deskripsi');
        final category = _categoryByName(
          service.textValue(row, 'nama_kategori'),
        );
        final type = service.textValue(row, 'jenis_transaksi') == 'Pemasukan'
            ? TransactionType.income
            : TransactionType.expense;
        return _current.transactions.any(
          (transaction) =>
              transaction.activityType == null &&
              transaction.title == title &&
              transaction.amount == amount &&
              transaction.description == description &&
              transaction.categoryId == category.id &&
              transaction.type == type,
        );
      case 'Hutang_Piutang':
        final name = service.textValue(row, 'nama');
        final contact = service.textValue(row, 'kontak_dummy');
        final amount = service.numberValue(row, 'jumlah');
        final type = service.textValue(row, 'jenis') == 'Piutang'
            ? DebtType.receivable
            : DebtType.payable;
        return _current.debts.any(
          (debt) =>
              debt.name == name &&
              debt.contact == contact &&
              debt.amount == amount &&
              debt.type == type,
        );
      case 'Aktivitas_Usaha':
        final activityType = service.operationKey(
          service.textValue(row, 'jenis_aktivitas'),
        );
        final productName = service.textValue(row, 'nama_produk_atau_bahan');
        final product = productName.isEmpty
            ? null
            : _productByName(productName);
        final quantityText = service.textValue(row, 'jumlah');
        final quantity = quantityText.isEmpty
            ? 1.0
            : service.numberValue(row, 'jumlah');
        final amountText = service.textValue(
          row,
          'harga_per_satuan_atau_jumlah_transaksi',
        );
        final unitPrice = amountText.isEmpty
            ? 0.0
            : service.numberValue(
                row,
                'harga_per_satuan_atau_jumlah_transaksi',
              );
        final date = service.dateValue(row, 'tanggal_aktivitas');
        final note = service.textValue(row, 'catatan');
        final payment = service.textValue(row, 'metode_pembayaran');
        return _current.transactions.any(
          (transaction) =>
              transaction.activityType == activityType &&
              transaction.productId == product?.id &&
              transaction.quantity == quantity &&
              transaction.unitPrice == unitPrice &&
              _sameDay(transaction.date, date) &&
              transaction.description == note &&
              transaction.paymentMethod == payment,
        );
      default:
        return false;
    }
  }

  ({DateTime start, DateTime end}) _budgetDateRange(
    String period,
    DateTime now,
  ) {
    switch (period) {
      case 'weekly':
        final today = DateTime(now.year, now.month, now.day);
        final start = today.subtract(Duration(days: today.weekday - 1));
        return (start: start, end: start.add(const Duration(days: 6)));
      case 'yearly':
        return (start: DateTime(now.year), end: DateTime(now.year, 12, 31));
      default:
        return (
          start: DateTime(now.year, now.month),
          end: DateTime(now.year, now.month + 1, 0),
        );
    }
  }

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

class FinanceState {
  const FinanceState({
    required this.categories,
    required this.transactions,
    required this.debts,
    required this.budgets,
    required this.notifications,
    required this.savings,
    this.importHistory = const [],
    this.products = const [],
    this.stockMovements = const [],
    this.calculatedBalance,
    this.isPrototypeTestMode = false,
  });

  factory FinanceState.initialState() {
    return const FinanceState(
      categories: [],
      transactions: [],
      debts: [],
      budgets: [],
      notifications: [],
      savings: [],
      importHistory: [],
      products: [],
      stockMovements: [],
    );
  }

  final List<FinanceCategory> categories;
  final List<FinanceTransaction> transactions;
  final List<DebtEntry> debts;
  final List<FinanceBudget> budgets;
  final List<FinanceNotification> notifications;
  final List<SavingsTarget> savings;
  final List<FinanceImportHistory> importHistory;
  final List<BusinessProduct> products;
  final List<StockMovement> stockMovements;
  final double? calculatedBalance;
  final bool isPrototypeTestMode;

  double get totalBalance =>
      calculatedBalance ??
      transactions.fold<double>(
        0,
        (total, item) => !item.isCashTransaction
            ? total
            : item.type == TransactionType.income
            ? total + item.amount
            : total - item.amount,
      );

  double monthlyTotal(TransactionType type) {
    final now = DateTime.now();
    return transactions
        .where(
          (item) =>
              item.isCashTransaction &&
              item.type == type &&
              item.date.year == now.year &&
              item.date.month == now.month,
        )
        .fold<double>(0, (sum, item) => sum + item.amount);
  }

  List<({String category, double amount})> get categorySummary {
    final totals = <String, double>{};
    for (final transaction in transactions.where(
      (item) => item.type == TransactionType.expense,
    )) {
      final category = categories.where(
        (item) => item.id == transaction.categoryId,
      );
      final name = category.isEmpty ? 'Lainnya' : category.first.name;
      totals[name] = (totals[name] ?? 0) + transaction.amount;
    }
    return totals.entries
        .map((entry) => (category: entry.key, amount: entry.value))
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
  }

  List<FinanceTransaction> get recentTransactions {
    return [...transactions]..sort((a, b) => b.date.compareTo(a.date));
  }

  double get revenue => revenueFor(transactions);

  double revenueFor(Iterable<FinanceTransaction> source) => source
      .where(
        (item) =>
            item.type == TransactionType.income &&
            item.activityType != 'purchase_return' &&
            item.activityType != 'purchase_return_variance',
      )
      .fold<double>(0, (total, item) => total + item.amount);

  double get salesReturns => _sumActivity(transactions, 'sales_return');

  double _sumActivity(Iterable<FinanceTransaction> source, String activity) =>
      source
          .where((item) => item.activityType == activity)
          .fold<double>(0, (total, item) => total + item.amount);

  double get costOfGoodsSold => _sumHpp(transactions, 'sale');

  double _sumHpp(Iterable<FinanceTransaction> source, String activity) => source
      .where((item) => item.activityType == activity)
      .fold<double>(0, (total, item) => total + item.hpp);

  double get returnedCostOfGoods => _sumHpp(transactions, 'sales_return');

  double grossProfitFor(Iterable<FinanceTransaction> source) {
    final rows = source.toList();
    return revenueFor(rows) -
        _sumActivity(rows, 'sales_return') -
        _sumHpp(rows, 'sale') +
        _sumHpp(rows, 'sales_return');
  }

  double get grossProfit => grossProfitFor(transactions);

  double operatingExpensesFor(Iterable<FinanceTransaction> source) => source
      .where(
        (item) =>
            item.type == TransactionType.expense &&
            item.activityType != 'purchase' &&
            item.activityType != 'sales_return',
      )
      .fold<double>(0, (total, item) => total + item.amount);

  double get operatingExpenses => operatingExpensesFor(transactions);

  double get netProfit => netProfitFor(transactions);

  double netProfitFor(Iterable<FinanceTransaction> source) {
    final rows = source.toList();
    final purchaseReturnGains = rows
        .where(
          (item) =>
              item.activityType == 'purchase_return_variance' &&
              item.type == TransactionType.income,
        )
        .fold<double>(0, (total, item) => total + item.amount);
    return grossProfitFor(rows) +
        purchaseReturnGains -
        operatingExpensesFor(rows);
  }

  double get inventoryValue =>
      products.fold<double>(0, (total, item) => total + item.inventoryValue);

  int get lowStockProductCount => products
      .where((product) => product.isLowStock || product.isOutOfStock)
      .length;

  int get outOfStockProductCount =>
      products.where((product) => product.isOutOfStock).length;

  BusinessProduct? get bestSellingProduct {
    final soldQuantities = <String, double>{};
    for (final transaction in transactions.where(
      (item) => item.activityType == 'sale' && item.productId != null,
    )) {
      soldQuantities.update(
        transaction.productId!,
        (quantity) => quantity + (transaction.quantity ?? 0),
        ifAbsent: () => transaction.quantity ?? 0,
      );
    }
    if (soldQuantities.isEmpty) return null;
    final productId = soldQuantities.entries
        .reduce((best, item) => item.value > best.value ? item : best)
        .key;
    return products.where((product) => product.id == productId).firstOrNull;
  }

  double get receivableTotal => debts
      .where((item) => item.type == DebtType.receivable)
      .fold<double>(0, (sum, item) => sum + item.amount);

  double get payableTotal => debts
      .where((item) => item.type == DebtType.payable)
      .fold<double>(0, (sum, item) => sum + item.amount);
}

class FinanceRepository extends AsyncNotifier<FinanceState> {
  ApiClient get _client => ApiClient.instance;
  FinanceState get _current => state.value ?? FinanceState.initialState();

  double get monthlyIncome => _current.monthlyTotal(TransactionType.income);
  double get monthlyExpense => _current.monthlyTotal(TransactionType.expense);
  double get totalBalance => _current.totalBalance;
  List<({String category, double amount})> get categorySummary =>
      _current.categorySummary;
  List<FinanceTransaction> get recentTransactions =>
      _current.recentTransactions;
  double get receivableTotal => _current.receivableTotal;
  double get payableTotal => _current.payableTotal;

  @override
  FutureOr<FinanceState> build() => _loadState();

  Future<FinanceState> _loadState() async {
    final response = await _client.get('/finance');
    final categoryRows = _rows(response, 'categories');
    final transactionRows = _rows(response, 'transactions');
    final balanceRows = _rows(response, 'cash_account_balances');
    final debtRows = _rows(response, 'debts');
    final budgetRows = _rows(response, 'budgets');
    final notificationRows = _rows(response, 'notifications');
    final savingsRows = _rows(response, 'savings');
    final importHistoryRows = _rows(response, 'import_history');
    final productRows = _rows(response, 'products');
    final movementRows = _rows(response, 'stock_movements');

    return FinanceState(
      categories: categoryRows.map(_categoryFromRow).toList(),
      transactions: transactionRows.map(_transactionFromRow).toList(),
      debts: debtRows.map(_debtFromRow).toList(),
      budgets: budgetRows.map(FinanceBudget.fromJson).toList(),
      notifications: notificationRows
          .map(FinanceNotification.fromJson)
          .toList(),
      savings: savingsRows.map(SavingsTarget.fromJson).toList(),
      importHistory: importHistoryRows
          .map(FinanceImportHistory.fromJson)
          .toList(),
      products: productRows.map(BusinessProduct.fromJson).toList(),
      stockMovements: movementRows.map(StockMovement.fromJson).toList(),
      isPrototypeTestMode: response['is_prototype_test_mode'] as bool? ?? false,
      calculatedBalance: balanceRows.fold<double>(
        0,
        (total, row) => total + (row['balance'] as num).toDouble(),
      ),
    );
  }

  Future<void> refresh() async {
    if (SupabaseService.isConfigured && _client.currentUser != null) {
      try {
        final workspace = await SupabaseService().getWorkspace();
        await _client.importExternalWorkspace(workspace);
        await _client.importExternalFinance(
          snapshot: Map<String, dynamic>.from(workspace['finance'] as Map),
          initialized: workspace['finance_initialized'] as bool? ?? false,
        );
        if (!await _client.hasExternalInventoryChanges &&
            !await _client.hasExternalFinanceChanges) {
          SupabaseService.markSyncSuccessful();
        }
      } catch (error, stackTrace) {
        SupabaseService.markSyncFailed(error);
        Error.throwWithStackTrace(CloudSyncException(error), stackTrace);
      }
    }
    await _reload();
  }

  Future<void> setPrototypeTestMode(bool enabled) async {
    await _client.setPrototypeTestMode(enabled);
    await _reload();
  }

  Future<String> exportBackupJson() => _client.exportBackupJson();

  SmartImportPreview previewWorkbook({
    required ExcelImportWorkbook workbook,
    required String fileName,
    required String fileHash,
  }) {
    return ExcelImportService().createPreview(
      workbook: workbook,
      fileName: fileName,
      fileHash: fileHash,
    );
  }

  SmartImportPreparation prepareWorkbook({
    required ExcelImportWorkbook parsedWorkbook,
    required String fileName,
    required String fileHash,
    required BusinessProfile currentProfile,
  }) {
    return const SmartImportOrchestrator().prepare(
      parsedWorkbook: parsedWorkbook,
      fileName: fileName,
      fileHash: fileHash,
      currentProfile: currentProfile,
      existingCategories: _current.categories,
      existingProducts: _current.products,
      existingSavings: _current.savings,
    );
  }

  Map<String, dynamic> previewWorkbookResponse({
    required ExcelImportWorkbook workbook,
    required String fileName,
    required String fileHash,
  }) {
    return previewWorkbook(
      workbook: workbook,
      fileName: fileName,
      fileHash: fileHash,
    ).toJson();
  }

  Future<void> restoreBackupJson(String jsonText) async {
    await _client.restoreBackupJson(jsonText);
    await _reload();
  }

  Future<void> cancelDebt(String debtId) async {
    await _client.delete('/debts/$debtId');
    await _reload();
  }

  Future<void> addTransaction(FinanceTransaction transaction) async {
    await _client.post(
      '/transactions',
      body: {
        'title': transaction.title,
        'category_id': transaction.categoryId.isEmpty
            ? null
            : transaction.categoryId,
        'amount': transaction.amount,
        'transaction_date': transaction.date.toIso8601String().substring(0, 10),
        'transaction_type': transaction.type.name,
        'description': transaction.description,
        'transaction_number': transaction.transactionNumber,
        'activity_type': transaction.activityType,
        'quantity': transaction.quantity,
        'unit': transaction.unit,
        'unit_price': transaction.unitPrice,
        'payment_method': transaction.paymentMethod,
        'product_id': transaction.productId,
        'hpp': transaction.hpp,
        'is_cash': transaction.isCashTransaction,
      },
    );
    await _reload();
  }

  Future<void> updateTransaction(FinanceTransaction transaction) async {
    if (transaction.activityType != null) {
      throw StateError(
        'Transaksi operasional tidak dapat diubah terpisah dari pergerakan stok.',
      );
    }
    await _client.put(
      '/transactions/${transaction.id}',
      body: {
        'title': transaction.title,
        'category_id': transaction.categoryId.isEmpty
            ? null
            : transaction.categoryId,
        'amount': transaction.amount,
        'transaction_date': transaction.date.toIso8601String().substring(0, 10),
        'transaction_type': transaction.type.name,
        'description': transaction.description,
      },
    );
    await _reload();
  }

  Future<void> deleteTransaction(String transactionId) async {
    if (_current.transactions.any(
      (transaction) =>
          transaction.id == transactionId && transaction.activityType != null,
    )) {
      throw StateError(
        'Transaksi operasional tidak dapat dihapus terpisah dari pergerakan stok.',
      );
    }
    await _client.delete('/transactions/$transactionId');
    await _reload();
  }

  Future<void> addCategory(FinanceCategory category) async {
    await _client.post(
      '/categories',
      body: {
        'name': category.name,
        'type': category.isExpense ? 'expense' : 'income',
        'icon_name': category.iconName,
        'color_value': category.colorValue,
      },
    );
    await _reload();
  }

  Future<void> applyBusinessTemplate(BusinessProfile profile) async {
    final template = profile.template;
    await _client.post(
      '/category-templates',
      body: {
        'categories': [
          ...template.incomeCategories.map(
            (name) => {
              'name': name,
              'type': 'income',
              'icon_name': 'trending_up',
              'color_value': 0xFF008F52,
            },
          ),
          ...template.expenseCategories.map(
            (name) => {
              'name': name,
              'type': 'expense',
              'icon_name': 'shopping_cart',
              'color_value': 0xFFF59E0B,
            },
          ),
        ],
      },
    );
    await _reload();
  }

  Future<FinanceImportSummary> importWorkbook({
    required ExcelImportWorkbook workbook,
    required String fileName,
    required String fileHash,
    required BusinessProfile currentProfile,
    required bool skipRepeatedFile,
  }) async {
    if (!workbook.canImport) {
      throw ArgumentError('Workbook belum lolos validasi.');
    }

    final service = ExcelImportService();
    final backup = await _client.exportBackupJson();
    final fingerprints = [
      for (final sheet in finBizImportHeaders.keys)
        for (final row in workbook.rowsFor(sheet))
          sha256.convert(utf8.encode(service.canonicalRow(row))).toString(),
    ];

    return _client.runWithExternalSyncSuspended(() async {
      var imported = 0;
      var skipped = 0;
      var cloudCommitted = false;
      var profile = currentProfile;
      try {
        final seenRows = <String>{
          for (final record in _current.importHistory)
            ...record.rowFingerprints,
        };
        final repeatedFile = _current.importHistory.any(
          (record) => record.fileHash == fileHash,
        );

        if (skipRepeatedFile && repeatedFile) {
          skipped = workbook.totalRows;
        } else {
          final profileRow = workbook.rowsFor('Profil_Usaha').firstOrNull;
          final parsedProfile = service.profileValue(workbook);
          if (profileRow != null && parsedProfile != null) {
            profile = BusinessProfile(
              businessName: parsedProfile.businessName,
              categoryId: parsedProfile.categoryId,
              subcategory: parsedProfile.subcategory,
              customCategory: parsedProfile.customCategory,
              customCategories: currentProfile.customCategories,
              stockEnabled: parsedProfile.stockEnabled,
              costingMethod: currentProfile.costingMethod,
            );
            if (_isDuplicate(profileRow, service, currentProfile)) {
              skipped++;
            } else {
              await _client.stageBusinessProfile(profile);
              imported++;
            }
            await applyBusinessTemplate(profile);
            seenRows.add(_rowFingerprint(profileRow, service));
          }

          for (final row in workbook.rowsFor('Kategori')) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            final name = service.textValue(row, 'nama_kategori');
            final type = service.textValue(row, 'jenis');
            final existing = _current.categories.where(
              (category) =>
                  category.name.trim().toLowerCase() == name.toLowerCase() &&
                  (category.isExpense ? 'Pengeluaran' : 'Pemasukan') == type,
            );
            if (existing.isNotEmpty) {
              skipped++;
            } else {
              await _client.post(
                '/categories',
                body: {
                  'name': name,
                  'type': type == 'Pengeluaran' ? 'expense' : 'income',
                  'icon_name': type == 'Pengeluaran'
                      ? 'shopping_cart'
                      : 'trending_up',
                  'color_value': type == 'Pengeluaran'
                      ? 0xFFF59E0B
                      : 0xFF008F52,
                },
              );
              await _reload();
              imported++;
            }
            seenRows.add(_rowFingerprint(row, service));
          }

          final productRows = workbook.rowsFor('Produk').toList()
            ..sort((a, b) {
              final aRaw = service.booleanValue(a, 'bahan_baku');
              final bRaw = service.booleanValue(b, 'bahan_baku');
              return aRaw == bRaw ? 0 : (aRaw ? -1 : 1);
            });
          for (final row in productRows) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            final name = service.textValue(row, 'nama_produk');
            final sku = service.textValue(row, 'sku');
            final targets = _current.products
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
            final match = ProductMatchingService().matchProduct(
              rawName: name,
              rawSku: sku,
              targets: targets,
              isRawMaterial: service.booleanValue(row, 'bahan_baku'),
              unit: service.textValue(row, 'satuan'),
            );
            if (match.bestCandidate != null &&
                match.bestCandidate!.confidence >= 0.68 &&
                !match.isAmbiguous &&
                !match.hasConflict) {
              skipped++;
            } else {
              final product = BusinessProduct(
                id: const Uuid().v4(),
                name: name,
                category: service.textValue(row, 'kategori_produk'),
                sku: sku,
                unit: service.textValue(row, 'satuan'),
                purchasePrice: service.numberValue(
                  row,
                  'harga_beli_atau_biaya_satuan',
                ),
                sellingPrice: service.numberValue(row, 'harga_jual'),
                stock: service.numberValue(row, 'stok_awal'),
                minimumStock: service.numberValue(row, 'batas_stok_menipis'),
                isRawMaterial: service.booleanValue(row, 'bahan_baku'),
              );
              await _client.post('/products', body: product.toJson());
              await _reload();
              imported++;
            }
            seenRows.add(_rowFingerprint(row, service));
          }

          for (final row in workbook.rowsFor('Resep_Produk')) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            final output = _productByName(
              service.textValue(row, 'nama_produk_jadi'),
            );
            final material = _productByName(
              service.textValue(row, 'nama_bahan_baku'),
            );
            final quantity = service.numberValue(
              row,
              'jumlah_bahan_per_1_unit_produk',
            );
            final existingComponent = output.recipe
                .where((component) => component.productId == material.id)
                .firstOrNull;
            if (existingComponent != null) {
              if (existingComponent.quantity != quantity) {
                throw StateError(
                  'Resep ${output.name} sudah memiliki jumlah bahan yang berbeda.',
                );
              }
              skipped++;
              continue;
            }
            final recipe = [
              ...output.recipe,
              ProductRecipeComponent(
                productId: material.id,
                quantity: quantity,
              ),
            ];
            final updated = BusinessProduct(
              id: output.id,
              name: output.name,
              category: output.category,
              sku: output.sku,
              unit: output.unit,
              purchasePrice: output.purchasePrice,
              averageCost: output.averageCost,
              sellingPrice: output.sellingPrice,
              stock: output.stock,
              minimumStock: output.minimumStock,
              isRawMaterial: output.isRawMaterial,
              recipe: recipe,
              createdAt: output.createdAt,
            );
            await _client.put('/products/${output.id}', body: updated.toJson());
            await _reload();
            imported++;
            seenRows.add(_rowFingerprint(row, service));
          }

          for (final row in workbook.rowsFor('Target_Tabungan')) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            final name = service.textValue(row, 'nama_target');
            final existing = _current.savings.where(
              (target) =>
                  target.name.trim().toLowerCase() == name.toLowerCase(),
            );
            if (existing.isNotEmpty) {
              skipped++;
            } else {
              await addSavingsTarget(
                name: name,
                targetAmount: service.numberValue(row, 'jumlah_target'),
              );
              imported++;
            }
            seenRows.add(_rowFingerprint(row, service));
          }

          for (final row in workbook.rowsFor('Aktivitas_Usaha')) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            if (_isDuplicate(row, service, profile)) {
              skipped++;
              continue;
            }
            final activityKey = service.operationKey(
              service.textValue(row, 'jenis_aktivitas'),
            )!;
            final type = BusinessOperationType.values.firstWhere(
              (item) => item.storageKey == activityKey,
            );
            final productName = service.textValue(
              row,
              'nama_produk_atau_bahan',
            );
            final needsProduct =
                type != BusinessOperationType.serviceIncome &&
                type != BusinessOperationType.expense;
            final product = needsProduct ? _productByName(productName) : null;
            final categoryName = service.textValue(
              row,
              'nama_kategori_transaksi',
            );
            final category = categoryName.isEmpty
                ? null
                : _categoryByName(categoryName);
            final quantityText = service.textValue(row, 'jumlah');
            final quantity = quantityText.isEmpty
                ? 1.0
                : service.numberValue(row, 'jumlah');
            final amountText = service.textValue(
              row,
              'harga_per_satuan_atau_jumlah_transaksi',
            );
            final amount = amountText.isEmpty
                ? 0.0
                : service.numberValue(
                    row,
                    'harga_per_satuan_atau_jumlah_transaksi',
                  );
            await recordBusinessOperation(
              type: type,
              categoryId: category?.id ?? '',
              productId: product?.id,
              quantity: quantity,
              unitPrice: amount,
              unit: product?.unit ?? 'layanan',
              paymentMethod: service.textValue(row, 'metode_pembayaran'),
              note: service.textValue(row, 'catatan'),
              restockReturn:
                  type != BusinessOperationType.salesReturn ||
                  service.booleanValue(row, 'barang_layak_dijual_kembali'),
              date: service.dateValue(row, 'tanggal_aktivitas'),
            );
            imported++;
            seenRows.add(_rowFingerprint(row, service));
          }

          for (final row in workbook.rowsFor('Transaksi_Manual')) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            if (_isDuplicate(row, service, profile)) {
              skipped++;
              continue;
            }
            final type = service.textValue(row, 'jenis_transaksi');
            final category = _categoryByName(
              service.textValue(row, 'nama_kategori'),
            );
            await addTransaction(
              FinanceTransaction(
                id: const Uuid().v4(),
                title: service.textValue(row, 'judul'),
                categoryId: category.id,
                amount: service.numberValue(row, 'jumlah'),
                date: DateTime.now(),
                type: type == 'Pemasukan'
                    ? TransactionType.income
                    : TransactionType.expense,
                description: service.textValue(row, 'deskripsi'),
              ),
            );
            imported++;
            seenRows.add(_rowFingerprint(row, service));
          }

          for (final row in workbook.rowsFor('Hutang_Piutang')) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            if (_isDuplicate(row, service, profile)) {
              skipped++;
              continue;
            }
            await addDebt(
              DebtEntry(
                id: const Uuid().v4(),
                name: service.textValue(row, 'nama'),
                contact: service.textValue(row, 'kontak_dummy'),
                amount: service.numberValue(row, 'jumlah'),
                dueDate: DateTime.now().add(const Duration(days: 14)),
                type: service.textValue(row, 'jenis') == 'Piutang'
                    ? DebtType.receivable
                    : DebtType.payable,
                description: 'Dicatat di FinBiz',
              ),
            );
            imported++;
            seenRows.add(_rowFingerprint(row, service));
          }

          for (final row in workbook.rowsFor('Setoran_Tabungan')) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            final targetName = service.textValue(row, 'nama_target');
            final target = _current.savings.firstWhere(
              (item) =>
                  item.name.trim().toLowerCase() == targetName.toLowerCase(),
            );
            await addSavingsContribution(
              target,
              service.numberValue(row, 'jumlah_setoran'),
            );
            imported++;
            seenRows.add(_rowFingerprint(row, service));
          }

          for (final row in workbook.rowsFor('Anggaran')) {
            if (_skipKnownRow(row, service, seenRows)) {
              skipped++;
              continue;
            }
            final amount = service.numberValue(row, 'batas_anggaran');
            final period = switch (service.textValue(row, 'periode')) {
              'Mingguan' => 'weekly',
              'Tahunan' => 'yearly',
              _ => 'monthly',
            };
            final range = _budgetDateRange(period, DateTime.now());
            final duplicate = _current.budgets.any(
              (budget) =>
                  budget.amount == amount &&
                  budget.period == period &&
                  _sameDay(budget.startDate, range.start) &&
                  _sameDay(budget.endDate, range.end),
            );
            if (duplicate) {
              skipped++;
            } else {
              await addBudget(
                amount: amount,
                period: period,
                startDate: range.start,
                endDate: range.end,
              );
              imported++;
            }
            seenRows.add(_rowFingerprint(row, service));
          }
        }

        final historyRecord = {
          'file_name': fileName,
          'file_hash': fileHash,
          'imported_count': imported,
          'skipped_count': skipped,
          'failed_count': 0,
          'status': imported == 0 ? 'skipped' : 'success',
          'row_fingerprints': fingerprints,
        };
        await _client.post('/import-history', body: historyRecord);
        await _reload();

        if (SupabaseService.isConfigured &&
            SupabaseService.currentUser != null) {
          await SupabaseService().importFinBizWorkspace(
            profile: profile,
            products: _client.externalProducts,
            stockMovements: _client.externalStockMovements,
            finance: _client.externalFinanceSnapshot,
          );
          cloudCommitted = true;
          await _client.markExternalInventorySynced();
          await _client.markExternalFinanceSynced();
          SupabaseService.markSyncSuccessful();
        }
        return FinanceImportSummary(
          imported: imported,
          skipped: skipped,
          failed: 0,
        );
      } catch (error, stackTrace) {
        if (cloudCommitted) {
          throw CloudSyncException(error);
        }
        try {
          await _client.restoreBackupJson(backup);
          await _client.stageBusinessProfile(currentProfile);
          await _reload();
        } catch (rollbackError) {
          throw FinanceImportRollbackException(error, rollbackError);
        }
        Error.throwWithStackTrace(error, stackTrace);
      }
    });
  }

  Future<void> updateCategory(FinanceCategory category) async {
    await _client.put(
      '/categories/${category.id}',
      body: {
        'name': category.name,
        'type': category.isExpense ? 'expense' : 'income',
        'icon_name': category.iconName,
        'color_value': category.colorValue,
      },
    );
    await _reload();
  }

  Future<void> deleteCategory(String categoryId) async {
    await _client.delete('/categories/$categoryId');
    await _reload();
  }

  Future<void> addProduct(BusinessProduct product) async {
    await _client.post('/products', body: product.toJson());
    await _reload();
  }

  Future<void> updateProduct(BusinessProduct product) async {
    await _client.put('/products/${product.id}', body: product.toJson());
    await _reload();
  }

  Future<void> deleteProduct(String productId) async {
    await _client.delete('/products/$productId');
    await _reload();
  }

  Future<void> recordBusinessOperation({
    required BusinessOperationType type,
    required String categoryId,
    String? productId,
    required double quantity,
    required double unitPrice,
    required String unit,
    required String paymentMethod,
    required String note,
    bool restockReturn = true,
    DateTime? date,
  }) async {
    await _client.post(
      '/business-operations',
      body: {
        'type': type.storageKey,
        'category_id': categoryId.isEmpty ? null : categoryId,
        'product_id': productId,
        'quantity': quantity,
        'unit_price': unitPrice,
        'unit': unit,
        'payment_method': paymentMethod,
        'note': note,
        'restock_return': restockReturn,
        'date': (date ?? DateTime.now()).toIso8601String(),
      },
    );
    await _reload();
  }

  Future<void> _syncPendingExternalData() async {
    if (!SupabaseService.isConfigured ||
        _client.currentUser == null ||
        _client.externalSyncSuspended) {
      return;
    }
    var didSync = false;
    if (await _client.hasExternalInventoryChanges) {
      await SupabaseService().saveInventory(
        products: _client.externalProducts,
        stockMovements: _client.externalStockMovements,
      );
      await _client.markExternalInventorySynced();
      didSync = true;
    }
    if (await _client.hasExternalFinanceChanges) {
      await SupabaseService().saveFinance(_client.externalFinanceSnapshot);
      await _client.markExternalFinanceSynced();
      didSync = true;
    }
    if (didSync) SupabaseService.markSyncSuccessful();
  }

  Future<void> addDebt(DebtEntry debt) async {
    await _client.post(
      '/debts',
      body: {
        'name': debt.name,
        'contact': debt.contact,
        'amount': debt.amount,
        'due_date': debt.dueDate.toIso8601String().substring(0, 10),
        'type': debt.type.name,
        'description': debt.description,
      },
    );
    await _reload();
  }

  Future<void> addSavingsTarget({
    required String name,
    required double targetAmount,
    DateTime? targetDate,
  }) async {
    await _client.post(
      '/savings',
      body: {
        'target_name': name.trim(),
        'target_amount': targetAmount,
        'target_date': targetDate?.toIso8601String().substring(0, 10),
      },
    );
    await _reload();
  }

  Future<void> addSavingsContribution(
    SavingsTarget target,
    double amount,
  ) async {
    if (amount <= 0 || target.currentAmount + amount > target.targetAmount) {
      throw ArgumentError('Jumlah setoran tidak valid.');
    }
    await _client.post(
      '/savings/${target.id}/contributions',
      body: {'amount': amount},
    );
    await _reload();
  }

  Future<void> deleteSavingsTarget(String targetId) async {
    await _client.delete('/savings/$targetId');
    await _reload();
  }

  Future<void> addBudget({
    required double amount,
    required String period,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    await _client.post(
      '/budgets',
      body: {
        'amount': amount,
        'period': period,
        'start_date': startDate.toIso8601String().substring(0, 10),
        'end_date': endDate.toIso8601String().substring(0, 10),
      },
    );
    await _reload();
  }

  Future<void> deleteBudget(String budgetId) async {
    await _client.delete('/budgets/$budgetId');
    await _reload();
  }

  List<Map<String, dynamic>> _rows(Map<String, dynamic> response, String key) {
    final rows = response[key] as List<dynamic>? ?? const [];
    return rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<void> _reload() async {
    state = const AsyncLoading();
    late final FinanceState loaded;
    try {
      loaded = await _loadState();
      state = AsyncData(loaded);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
    try {
      await _syncPendingExternalData();
    } catch (error, stackTrace) {
      state = AsyncData(loaded);
      SupabaseService.markSyncFailed(error);
      Error.throwWithStackTrace(CloudSyncException(error), stackTrace);
    }
  }

  FinanceCategory _categoryFromRow(Map<String, dynamic> row) => FinanceCategory(
    id: row['id'] as String,
    name: row['name'] as String,
    iconName: row['icon_name'] as String? ?? 'category',
    colorValue: (row['color_value'] as num?)?.toInt() ?? 0xFF94A3B8,
    isExpense: row['type'] == 'expense',
  );
  FinanceTransaction _transactionFromRow(Map<String, dynamic> row) =>
      FinanceTransaction(
        id: row['id'] as String,
        title: row['title'] as String? ?? '',
        categoryId: row['category_id'] as String? ?? '',
        amount: (row['amount'] as num).toDouble(),
        date: DateTime.parse(row['transaction_date'] as String),
        type: transactionTypeFromString(row['transaction_type'] as String),
        description: row['description'] as String? ?? '',
        transactionNumber: row['transaction_number'] as String?,
        activityType: row['activity_type'] as String?,
        quantity: (row['quantity'] as num?)?.toDouble(),
        unit: row['unit'] as String?,
        unitPrice: (row['unit_price'] as num?)?.toDouble(),
        paymentMethod: row['payment_method'] as String?,
        productId: row['product_id'] as String?,
        hpp: (row['hpp'] as num? ?? 0).toDouble(),
        isCashTransaction: row['is_cash'] as bool? ?? true,
      );
  DebtEntry _debtFromRow(Map<String, dynamic> row) => DebtEntry(
    id: row['id'] as String,
    name: row['name'] as String,
    contact: row['contact'] as String? ?? '',
    amount: (row['amount'] as num).toDouble(),
    dueDate: DateTime.parse(row['due_date'] as String),
    type: DebtType.values.firstWhere(
      (type) => type.name == row['type'],
      orElse: () => DebtType.payable,
    ),
    description: row['description'] as String? ?? '',
  );
}

final financeRepositoryProvider =
    AsyncNotifierProvider<FinanceRepository, FinanceState>(
      FinanceRepository.new,
    );

String financeErrorMessage(Object error) {
  if (error is CloudSyncException) {
    return 'Data tersimpan di perangkat, tetapi gagal disinkronkan ke Supabase: ${error.cause}';
  }
  if (error is ApiException) {
    if (error.statusCode == 403) {
      return 'Anda tidak memiliki izin untuk operasi ini.';
    }
    if (error.statusCode == 422) {
      return 'Data tidak valid: ${error.message}';
    }
  }
  return 'Terjadi kesalahan saat menyimpan data. Coba lagi.';
}

class CloudSyncException implements Exception {
  const CloudSyncException(this.cause);

  final Object cause;

  @override
  String toString() => cause.toString();
}

class FinanceImportRollbackException implements Exception {
  const FinanceImportRollbackException(this.importError, this.rollbackError);

  final Object importError;
  final Object rollbackError;

  @override
  String toString() =>
      'Import gagal ($importError) dan pemulihan data lama juga gagal ($rollbackError).';
}
