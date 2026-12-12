import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/api_client.dart';
import '../services/supabase_service.dart';
import '../models/finance_models.dart';
import '../models/business_models.dart';

class FinanceState {
  const FinanceState({
    required this.categories,
    required this.transactions,
    required this.debts,
    required this.budgets,
    required this.notifications,
    required this.savings,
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
    if (!SupabaseService.isConfigured || _client.currentUser == null) return;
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
