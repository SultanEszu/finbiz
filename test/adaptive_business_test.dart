import 'package:finbiz/data/models/business_models.dart';
import 'package:finbiz/data/models/finance_models.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:finbiz/data/services/api_client.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'pembelian, produksi, penjualan, retur, dan penyesuaian stok konsisten',
    () async {
      SharedPreferences.setMockInitialValues({});
      final client = ApiClient.instance;
      await client.initialize();
      final auth = AuthService(client);
      await auth.register(
        email: 'usaha@contoh.id',
        password: 'Finbiz123',
        fullName: 'Usaha Rendang',
        phone: '08123456789',
      );
      await client.post(
        '/categories',
        body: {
          'name': 'PRODUCTION_ONLY',
          'type': 'income',
          'icon_name': 'store',
          'color_value': 0xFF008F52,
        },
      );
      final userId = auth.currentUser!.id;
      await client.setPrototypeTestMode(true);
      final preferences = await SharedPreferences.getInstance();
      expect(
        preferences.getString('finbiz_pretest_backup_${userId}_v1'),
        isNotNull,
      );
      final initialTestState = await client.get('/finance');
      expect(
        (initialTestState['categories'] as List<dynamic>).any(
          (row) => (row as Map)['name'] == 'PRODUCTION_ONLY',
        ),
        isFalse,
      );
      final initialTestProfile = await auth.getProfile();
      expect(initialTestProfile?.businessProfile.businessName, isEmpty);
      expect(initialTestProfile?.businessProfile.stockEnabled, isFalse);
      await auth.updateBusinessProfile(
        const BusinessProfile(
          businessName: 'Rumah Makan Minang Test',
          categoryId: 'culinary',
          subcategory: 'Rumah Makan Padang',
          stockEnabled: true,
        ),
      );
      final savedProfile = await auth.getProfile();
      expect(
        savedProfile?.businessProfile.businessName,
        'Rumah Makan Minang Test',
      );
      expect(savedProfile?.businessProfile.subcategory, 'Rumah Makan Padang');
      final templateResult = await client.post(
        '/category-templates',
        body: {
          'categories': [
            {'name': 'Penjualan produk', 'type': 'income'},
            {'name': 'Pembelian persediaan', 'type': 'expense'},
            {'name': 'Retur penjualan', 'type': 'expense'},
            {'name': 'Retur pembelian', 'type': 'income'},
          ],
        },
      );
      final repeatedTemplateResult = await client.post(
        '/category-templates',
        body: {
          'categories': [
            {'name': 'Penjualan produk', 'type': 'income'},
            {'name': 'Pembelian persediaan', 'type': 'expense'},
            {'name': 'Retur penjualan', 'type': 'expense'},
            {'name': 'Retur pembelian', 'type': 'income'},
          ],
        },
      );
      expect(templateResult['added'], 4);
      expect(repeatedTemplateResult['added'], 0);
      final financeBefore = await client.get('/finance');
      final categories = (financeBefore['categories'] as List<dynamic>)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      final incomeCategory = categories.firstWhere(
        (row) => row['name'] == 'Penjualan produk',
      );
      final purchaseCategory = categories.firstWhere(
        (row) => row['name'] == 'Pembelian persediaan',
      );
      final returnCategory = categories.firstWhere(
        (row) => row['name'] == 'Retur penjualan',
      );
      final purchaseReturnCategory = categories.firstWhere(
        (row) => row['name'] == 'Retur pembelian',
      );
      expect(incomeCategory['type'], 'income');
      expect(purchaseCategory['type'], 'expense');
      expect(returnCategory['type'], 'expense');
      expect(purchaseReturnCategory['type'], 'income');

      final rawMaterialResult = await client.post(
        '/products',
        body: BusinessProduct(
          id: 'raw',
          name: 'Daging',
          category: 'Bahan baku',
          sku: 'DAGING-01',
          unit: 'kg',
          purchasePrice: 2,
          sellingPrice: 5,
          stock: 10,
          minimumStock: 2,
          isRawMaterial: true,
        ).toJson(),
      );
      final rawMaterial = BusinessProduct.fromJson(
        Map<String, dynamic>.from(rawMaterialResult['product'] as Map),
      );
      final finishedProductResult = await client.post(
        '/products',
        body: BusinessProduct(
          id: 'finished',
          name: 'Rendang',
          category: 'Produk jadi',
          sku: 'RENDANG-01',
          unit: 'porsi',
          purchasePrice: 1,
          sellingPrice: 12,
          stock: 0,
          minimumStock: 1,
          recipe: [
            ProductRecipeComponent(productId: rawMaterial.id, quantity: 2),
          ],
        ).toJson(),
      );
      final finishedProduct = BusinessProduct.fromJson(
        Map<String, dynamic>.from(finishedProductResult['product'] as Map),
      );

      Future<void> record({
        required String type,
        required String? productId,
        required double quantity,
        required double unitPrice,
        String? categoryId,
        String? dateValue,
      }) async {
        await client.post(
          '/business-operations',
          body: {
            'type': type,
            'product_id': productId,
            'quantity': quantity,
            'unit_price': unitPrice,
            'unit': 'kg',
            'category_id': categoryId,
            'payment_method': 'Tunai',
            'note': '',
            'date': dateValue ?? DateTime(2026, 12, 1).toIso8601String(),
          },
        );
      }

      final beforeInvalidInputs = await client.get('/finance');
      await expectLater(
        record(
          type: 'purchase',
          productId: rawMaterial.id,
          quantity: 1,
          unitPrice: -500,
          categoryId: purchaseCategory['id'] as String,
        ),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        record(
          type: 'purchase',
          productId: rawMaterial.id,
          quantity: 0,
          unitPrice: 0,
          categoryId: purchaseCategory['id'] as String,
        ),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        record(
          type: 'purchase',
          productId: rawMaterial.id,
          quantity: 1,
          unitPrice: 1,
          categoryId: purchaseCategory['id'] as String,
          dateValue: '2026-02-31T12:00:00',
        ),
        throwsA(isA<ApiException>()),
      );
      final afterInvalidInputs = await client.get('/finance');
      expect(
        (afterInvalidInputs['transactions'] as List<dynamic>).length,
        (beforeInvalidInputs['transactions'] as List<dynamic>).length,
      );
      expect(
        (afterInvalidInputs['stock_movements'] as List<dynamic>).length,
        (beforeInvalidInputs['stock_movements'] as List<dynamic>).length,
      );
      expect(
        (afterInvalidInputs['products'] as List<dynamic>)
            .map(
              (row) => BusinessProduct.fromJson(
                Map<String, dynamic>.from(row as Map),
              ).stock,
            )
            .toList(),
        (beforeInvalidInputs['products'] as List<dynamic>)
            .map(
              (row) => BusinessProduct.fromJson(
                Map<String, dynamic>.from(row as Map),
              ).stock,
            )
            .toList(),
      );

      await record(
        type: 'purchase',
        productId: rawMaterial.id,
        quantity: 5,
        unitPrice: 4,
        categoryId: purchaseCategory['id'] as String,
      );
      await record(
        type: 'purchase_return',
        productId: rawMaterial.id,
        quantity: 1,
        unitPrice: 4,
        categoryId: purchaseReturnCategory['id'] as String,
      );
      await record(
        type: 'production',
        productId: finishedProduct.id,
        quantity: 4,
        unitPrice: 0,
      );
      await record(
        type: 'sale',
        productId: finishedProduct.id,
        quantity: 1,
        unitPrice: 12,
        categoryId: incomeCategory['id'] as String,
      );

      final beforeFailedSale = await client.get('/finance');
      expect(
        (beforeFailedSale['transactions'] as List<dynamic>).every(
          (row) => (row as Map)['test_tag'] == 'TEST_FINBIZ',
        ),
        isTrue,
      );
      expect(
        (beforeFailedSale['products'] as List<dynamic>).every(
          (row) => (row as Map)['test_tag'] == 'TEST_FINBIZ',
        ),
        isTrue,
      );
      expect(
        (beforeFailedSale['categories'] as List<dynamic>)
            .where(
              (row) => {
                'Penjualan produk',
                'Pembelian persediaan',
                'Retur penjualan',
                'Retur pembelian',
              }.contains((row as Map)['name']),
            )
            .every((row) => (row as Map)['test_tag'] == 'TEST_FINBIZ'),
        isTrue,
      );
      final afterSaleState = _financeState(beforeFailedSale);
      expect(
        afterSaleState.products.firstWhere((p) => p.id == rawMaterial.id).stock,
        6,
      );
      expect(
        afterSaleState.products
            .firstWhere((p) => p.id == finishedProduct.id)
            .stock,
        3,
      );
      expect(afterSaleState.totalBalance, -4);
      expect(
        afterSaleState.grossProfit,
        closeTo(12 - (8 * (40 / 15) / 4), 0.0001),
      );
      expect(afterSaleState.operatingExpenses, 0);
      expect(afterSaleState.netProfit, closeTo(8, 0.0001));
      final beforeFailedProducts =
          (beforeFailedSale['products'] as List<dynamic>)
              .map(
                (row) => BusinessProduct.fromJson(
                  Map<String, dynamic>.from(row as Map),
                ),
              )
              .toList();
      await expectLater(
        record(
          type: 'sale',
          productId: finishedProduct.id,
          quantity: 100,
          unitPrice: 12,
          categoryId: incomeCategory['id'] as String,
        ),
        throwsA(isA<ApiException>()),
      );
      final afterFailedSale = await client.get('/finance');
      expect(
        (afterFailedSale['transactions'] as List<dynamic>).length,
        (beforeFailedSale['transactions'] as List<dynamic>).length,
      );
      expect(
        (afterFailedSale['products'] as List<dynamic>)
            .map(
              (row) => BusinessProduct.fromJson(
                Map<String, dynamic>.from(row as Map),
              ),
            )
            .map((product) => product.stock)
            .toList(),
        beforeFailedProducts.map((product) => product.stock).toList(),
      );

      await record(
        type: 'sales_return',
        productId: finishedProduct.id,
        quantity: 1,
        unitPrice: 12,
        categoryId: returnCategory['id'] as String,
      );
      final afterReturn = await client.get('/finance');
      final returnState = _financeState(afterReturn);
      expect(
        returnState.products.firstWhere((p) => p.id == rawMaterial.id).stock,
        6,
      );
      expect(
        returnState.products
            .firstWhere((p) => p.id == finishedProduct.id)
            .stock,
        4,
      );
      expect(returnState.operatingExpenses, 0);
      expect(returnState.grossProfit, closeTo(0, 0.0001));
      expect(returnState.netProfit, closeTo(4 / 3, 0.0001));

      final balanceBeforeAdjustment = returnState.totalBalance;
      await record(
        type: 'adjustment_out',
        productId: finishedProduct.id,
        quantity: 1,
        unitPrice: 0,
      );
      final finalState = _financeState(await client.get('/finance'));
      expect(
        finalState.products.firstWhere((p) => p.id == finishedProduct.id).stock,
        3,
      );
      expect(finalState.totalBalance, balanceBeforeAdjustment);
      expect(finalState.operatingExpenses, greaterThan(0));
      expect(finalState.stockMovements, isNotEmpty);
      expect(
        finalState.transactions.every((t) => t.transactionNumber != null),
        isTrue,
      );
      expect(
        ((await client.get('/finance'))['stock_movements'] as List<dynamic>)
            .every((row) => (row as Map)['test_tag'] == 'TEST_FINBIZ'),
        isTrue,
      );

      await client.setPrototypeTestMode(false);
      final productionState = await client.get('/finance');
      expect(productionState['transactions'], isEmpty);
      expect(productionState['products'], isEmpty);
      expect(
        (productionState['categories'] as List<dynamic>).any(
          (row) => (row as Map)['name'] == 'PRODUCTION_ONLY',
        ),
        isTrue,
      );
      expect((await auth.getProfile())?.businessProfile.businessName, isEmpty);

      await client.setPrototypeTestMode(true);
      final restoredTestState = await client.get('/finance');
      expect(restoredTestState['transactions'], isNotEmpty);
      expect(
        (await auth.getProfile())?.businessProfile.businessName,
        'Rumah Makan Minang Test',
      );
    },
  );
}

FinanceState _financeState(Map<String, dynamic> response) {
  final categories = (response['categories'] as List<dynamic>)
      .map(
        (row) => FinanceCategory(
          id: (row as Map)['id'] as String,
          name: row['name'] as String,
          iconName: row['icon_name'] as String? ?? 'category',
          colorValue: row['color_value'] as int? ?? 0xFF008F52,
          isExpense: row['type'] == 'expense',
        ),
      )
      .toList();
  final transactions = (response['transactions'] as List<dynamic>).map((row) {
    final item = Map<String, dynamic>.from(row as Map);
    return FinanceTransaction(
      id: item['id'] as String,
      title: item['title'] as String,
      categoryId: item['category_id'] as String? ?? '',
      amount: (item['amount'] as num).toDouble(),
      date: DateTime.parse(item['transaction_date'] as String),
      type: transactionTypeFromString(item['transaction_type'] as String),
      description: item['description'] as String? ?? '',
      activityType: item['activity_type'] as String?,
      transactionNumber: item['transaction_number'] as String?,
      quantity: (item['quantity'] as num?)?.toDouble(),
      productId: item['product_id'] as String?,
      hpp: (item['hpp'] as num? ?? 0).toDouble(),
      isCashTransaction: item['is_cash'] as bool? ?? true,
    );
  }).toList();
  final products = (response['products'] as List<dynamic>)
      .map(
        (row) =>
            BusinessProduct.fromJson(Map<String, dynamic>.from(row as Map)),
      )
      .toList();
  final movements = (response['stock_movements'] as List<dynamic>)
      .map(
        (row) => StockMovement.fromJson(Map<String, dynamic>.from(row as Map)),
      )
      .toList();
  final balanceRows = response['cash_account_balances'] as List<dynamic>;
  return FinanceState(
    categories: categories,
    transactions: transactions,
    debts: const [],
    budgets: const [],
    notifications: const [],
    savings: const [],
    products: products,
    stockMovements: movements,
    calculatedBalance: (balanceRows.first as Map)['balance'] as double,
  );
}
