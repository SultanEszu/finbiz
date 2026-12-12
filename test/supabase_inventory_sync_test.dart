import 'package:finbiz/data/models/app_user.dart';
import 'package:finbiz/data/models/business_models.dart';
import 'package:finbiz/data/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'remote workspace is imported and local pending changes are preserved',
    () async {
      SharedPreferences.setMockInitialValues({});
      final client = ApiClient.instance;
      await client.initialize();
      final user = const AppUser(
        id: 'supabase-user-1',
        email: 'usaha@example.com',
      );
      await client.setExternalSession(user: user);

      final profile = {
        'id': user.id,
        'email': user.email,
        'full_name': 'Pemilik Usaha',
        'role': 'user',
        ...const BusinessProfile(
          businessName: 'Toko Cloud',
          categoryId: 'trade',
          subcategory: 'Toko kelontong',
          stockEnabled: true,
        ).toJson(),
      };
      final remoteProduct = _product(
        id: 'remote-product',
        name: 'Produk cloud',
      );
      final remoteWorkspace = {
        'profile': profile,
        'products': [remoteProduct.toJson()],
        'stock_movements': <Map<String, dynamic>>[],
        'finance': {
          'categories': [
            {
              'id': 'cloud-category',
              'name': 'Penjualan Cloud',
              'type': 'income',
              'icon_name': 'store',
              'color_value': 0xFF008F52,
            },
          ],
          'transactions': <Map<String, dynamic>>[],
          'debts': <Map<String, dynamic>>[],
          'budgets': <Map<String, dynamic>>[],
          'notifications': <Map<String, dynamic>>[],
          'savings': <Map<String, dynamic>>[],
        },
        'finance_initialized': true,
      };

      expect(await client.importExternalWorkspace(remoteWorkspace), isFalse);
      expect(
        await client.importExternalFinance(
          snapshot: Map<String, dynamic>.from(
            remoteWorkspace['finance'] as Map,
          ),
          initialized: true,
        ),
        isFalse,
      );
      expect(client.externalProducts.single.name, 'Produk cloud');
      expect((await client.get('/finance'))['categories'], hasLength(1));

      await client.post(
        '/products',
        body: _product(id: 'local-product', name: 'Produk lokal').toJson(),
      );
      await client.post(
        '/transactions',
        body: {
          'title': 'Transaksi lokal',
          'category_id': 'cloud-category',
          'amount': 100,
          'transaction_date': '2026-12-09',
          'transaction_type': 'income',
          'description': '',
        },
      );
      expect(await client.hasExternalInventoryChanges, isTrue);
      expect(await client.hasExternalFinanceChanges, isTrue);

      expect(await client.importExternalWorkspace(remoteWorkspace), isTrue);
      expect(
        await client.importExternalFinance(
          snapshot: Map<String, dynamic>.from(
            remoteWorkspace['finance'] as Map,
          ),
          initialized: true,
        ),
        isTrue,
      );
      expect(client.externalProducts.map((product) => product.name).toSet(), {
        'Produk cloud',
        'Produk lokal',
      });
      expect(
        (await client.get('/auth/me'))['user']['business_name'],
        'Toko Cloud',
      );
      expect((await client.get('/finance'))['transactions'], hasLength(1));

      await client.setExternalSession(
        user: const AppUser(id: 'new-supabase-user', email: 'baru@example.com'),
      );
      final localSeedCategories =
          (await client.get('/finance'))['categories'] as List<dynamic>;
      expect(
        await client.importExternalFinance(
          snapshot: const {
            'categories': [],
            'transactions': [],
            'debts': [],
            'budgets': [],
            'notifications': [],
            'savings': [],
          },
          initialized: false,
        ),
        isTrue,
      );
      expect(localSeedCategories, isNotEmpty);
      expect(await client.hasExternalFinanceChanges, isTrue);
    },
  );
}

BusinessProduct _product({required String id, required String name}) =>
    BusinessProduct(
      id: id,
      name: name,
      category: 'Persediaan',
      sku: id,
      unit: 'pcs',
      purchasePrice: 10,
      sellingPrice: 20,
      stock: 3,
      minimumStock: 1,
    );
