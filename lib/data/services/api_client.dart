import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import '../models/business_models.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient._();

  static final instance = ApiClient._();
  final StreamController<AppUser?> _sessionChanges =
      StreamController<AppUser?>.broadcast(sync: true);

  static const _accountsKey = 'finbiz_accounts_v1';
  static const _financeKey = 'finbiz_finance_v1';
  static const _sessionKey = 'finbiz_session_v1';
  static const _prototypeEmail = 'siqqidaye@gmail.com';
  static const _prototypeUsername = 'siqqid';
  static const _testFinanceKeyPrefix = 'finbiz_finance_test_';
  static const _testProfileKeyPrefix = 'finbiz_profile_test_';
  static const _testModeKeyPrefix = 'finbiz_test_mode_';
  static const _testBackupKeyPrefix = 'finbiz_pretest_backup_';
  static const _externalFinanceKeyPrefix = 'finbiz_cloud_finance_';
  static const _externalSyncKeyPrefix = 'finbiz_cloud_inventory_pending_';
  static const _externalProfileKeyPrefix = 'finbiz_cloud_profile_';
  static const _externalFinanceSyncKeyPrefix = 'finbiz_cloud_finance_pending_';

  AppUser? _currentUser;
  final Map<String, String> _passwordResetTokens = {};
  final List<Map<String, dynamic>> _categories = [];
  final List<Map<String, dynamic>> _transactions = [];
  final List<Map<String, dynamic>> _debts = [];
  final List<Map<String, dynamic>> _budgets = [];
  final List<Map<String, dynamic>> _notifications = [];
  final List<Map<String, dynamic>> _savings = [];
  final List<Map<String, dynamic>> _importHistory = [];
  final List<Map<String, dynamic>> _products = [];
  final List<Map<String, dynamic>> _stockMovements = [];
  List<Map<String, dynamic>> _accounts = [];
  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _testBusinessProfile = {};
  Future<void> _mutation = Future<void>.value();
  bool _initialized = false;
  bool _prototypeTestMode = false;
  bool _externalSession = false;
  int _externalSyncSuspension = 0;
  int _lastIdTimestamp = 0;

  String get baseUrl => '';
  AppUser? get currentUser => _currentUser;
  bool get isPrototypeTestMode => _prototypeTestMode;
  bool get externalSyncSuspended => _externalSyncSuspension > 0;

  Future<T> runWithExternalSyncSuspended<T>(
    Future<T> Function() action,
  ) async {
    _externalSyncSuspension++;
    try {
      return await action();
    } finally {
      _externalSyncSuspension--;
    }
  }

  Future<void> stageBusinessProfile(BusinessProfile profile) async {
    if (_externalSession) {
      await updateExternalProfile(profile.toJson());
    } else {
      await patch('/business-profile', body: profile.toJson());
    }
  }

  Stream<AppUser?> get authStateChanges => Stream.multi((controller) {
    controller.add(_currentUser);
    final subscription = _sessionChanges.stream.listen(controller.add);
    controller.onCancel = subscription.cancel;
  });

  Future<void> initialize() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();

    final accountsRaw = prefs.getString(_accountsKey);
    if (accountsRaw != null) {
      _accounts = (jsonDecode(accountsRaw) as List<dynamic>)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
    }

    final sessionRaw = prefs.getString(_sessionKey);
    if (sessionRaw != null) {
      final session = Map<String, dynamic>.from(jsonDecode(sessionRaw) as Map);
      final account = _accounts
          .where((item) => item['id'] == session['user_id'])
          .firstOrNull;
      if (account != null &&
          (account['password_hash'] as String? ?? '').isNotEmpty) {
        _profile = Map<String, dynamic>.from(account);
        _setCurrentUser(
          AppUser(
            id: account['id'] as String,
            email: account['email'] as String,
          ),
        );
      } else {
        await prefs.remove(_sessionKey);
      }
    }

    _prototypeTestMode =
        _currentUser != null &&
        (prefs.getBool(_testModeKey(_currentUser!.id)) ?? false);
    if (_isPrototypeAccount(_currentUser)) {
      await _preparePrototypeAccount(prefs, _currentUser!);
    }
    await _loadTestBusinessProfile(prefs);
    await _loadFinanceData(prefs, _activeFinanceKey);
    _initialized = true;
  }

  Future<void> _loadFinanceData(
    SharedPreferences prefs,
    String storageKey,
  ) async {
    final financeRaw = prefs.getString(storageKey);
    if (financeRaw == null) {
      _clearFinance();
      _seedData();
      await _persistFinance(markExternalPending: false);
      return;
    }
    final data = Map<String, dynamic>.from(jsonDecode(financeRaw) as Map);
    _replaceList(_categories, data['categories']);
    _replaceList(_transactions, data['transactions']);
    _replaceList(_debts, data['debts']);
    _replaceList(_budgets, data['budgets']);
    _replaceList(_notifications, data['notifications']);
    _replaceList(_savings, data['savings']);
    _replaceList(_importHistory, data['import_history']);
    _replaceList(_products, data['products']);
    _replaceList(_stockMovements, data['stock_movements']);
  }

  void _clearFinance() {
    _categories.clear();
    _transactions.clear();
    _debts.clear();
    _budgets.clear();
    _notifications.clear();
    _savings.clear();
    _importHistory.clear();
    _products.clear();
    _stockMovements.clear();
  }

  Future<void> _loadTestBusinessProfile(SharedPreferences prefs) async {
    _testBusinessProfile = {};
    final userId = _currentUser?.id;
    if (!_prototypeTestMode || userId == null) return;
    final profileJson = prefs.getString(_testProfileKey(userId));
    if (profileJson != null) {
      _testBusinessProfile = Map<String, dynamic>.from(
        jsonDecode(profileJson) as Map,
      );
    }
    if (_isPrototypeAccount(_currentUser) &&
        (_testBusinessProfile['business_name'] as String? ?? '')
            .trim()
            .isEmpty) {
      _testBusinessProfile = {
        ...const BusinessProfile(
          businessName: 'Rumah Makan Minang Test',
          categoryId: 'culinary',
          subcategory: 'Rumah Makan Padang',
          stockEnabled: true,
        ).toJson(),
        ..._testBusinessProfile,
        'business_name': 'Rumah Makan Minang Test',
        'business_category_id': 'culinary',
        'business_subcategory': 'Rumah Makan Padang',
        'business_stock_enabled': true,
        'test_tag': 'TEST_FINBIZ',
      };
      await prefs.setString(
        _testProfileKey(userId),
        jsonEncode(_testBusinessProfile),
      );
    }
  }

  String get _activeFinanceKey {
    final userId = _currentUser?.id;
    if (_externalSession && userId != null) {
      return '$_externalFinanceKeyPrefix${userId}_v1';
    }
    if (_prototypeTestMode && userId != null) {
      return '$_testFinanceKeyPrefix${userId}_v1';
    }
    return _financeKey;
  }

  String _testModeKey(String userId) => '$_testModeKeyPrefix$userId';
  String _testProfileKey(String userId) => '$_testProfileKeyPrefix${userId}_v1';
  String _testBackupKey(String userId) => '$_testBackupKeyPrefix${userId}_v1';

  bool _isPrototypeAccount(AppUser? user) =>
      user?.email.toLowerCase() == _prototypeEmail;

  Future<void> _preparePrototypeAccount(
    SharedPreferences prefs,
    AppUser user,
  ) async {
    final accountIndex = _accounts.indexWhere((item) => item['id'] == user.id);
    if (accountIndex >= 0 &&
        _accounts[accountIndex]['username'] != _prototypeUsername) {
      _accounts[accountIndex]['username'] = _prototypeUsername;
      await _persistAccounts();
      _profile = Map<String, dynamic>.from(_accounts[accountIndex]);
    }

    if (!(prefs.getBool(_testModeKey(user.id)) ?? false)) {
      if (!prefs.containsKey(_testBackupKey(user.id))) {
        await prefs.setString(
          _testBackupKey(user.id),
          prefs.getString(_financeKey) ?? '{}',
        );
      }
      await prefs.setBool(_testModeKey(user.id), true);
    }
    _prototypeTestMode = true;
  }

  Future<void> setPrototypeTestMode(bool enabled) async {
    await initialize();
    final user = _currentUser;
    if (user == null) {
      throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
    }
    if (_prototypeTestMode == enabled) return;

    final prefs = await SharedPreferences.getInstance();
    await _serialized(() async {
      if (enabled) {
        await prefs.setString(
          _testBackupKey(user.id),
          prefs.getString(_financeKey) ?? '{}',
        );
        await prefs.setBool(_testModeKey(user.id), true);
      } else {
        await prefs.remove(_testModeKey(user.id));
      }
      _prototypeTestMode = enabled;
      await _loadTestBusinessProfile(prefs);
      await _loadFinanceData(prefs, _activeFinanceKey);
      return null;
    });
  }

  void _seedData() {
    _categories.addAll([
      _tagTestData({
        'id': 'cat-1',
        'name': 'Penjualan',
        'type': 'income',
        'icon_name': 'store',
        'color_value': 0xFF10B981,
      }),
      _tagTestData({
        'id': 'cat-2',
        'name': 'Operasional',
        'type': 'expense',
        'icon_name': 'business',
        'color_value': 0xFFF59E0B,
      }),
      _tagTestData({
        'id': 'cat-3',
        'name': 'Gaji',
        'type': 'expense',
        'icon_name': 'people',
        'color_value': 0xFF6366F1,
      }),
    ]);
  }

  void _replaceList(List<Map<String, dynamic>> target, dynamic raw) {
    target
      ..clear()
      ..addAll(
        (raw as List<dynamic>? ?? const []).map(
          (row) => Map<String, dynamic>.from(row as Map),
        ),
      );
  }

  Future<T> _serialized<T>(Future<T> Function() action) async {
    final completer = Completer<T>();
    _mutation = _mutation.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    });
    await _mutation;
    return completer.future;
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? query,
  }) async {
    await initialize();
    if (path == '/finance') {
      final balance = _transactions.fold<double>(0, (total, row) {
        if (row['is_cash'] == false) return total;
        final amount = (row['amount'] as num).toDouble();
        return row['transaction_type'] == 'income'
            ? total + amount
            : total - amount;
      });
      return {
        'categories': List<Map<String, dynamic>>.from(_categories),
        'transactions': List<Map<String, dynamic>>.from(_transactions),
        'cash_account_balances': [
          {'balance': balance},
        ],
        'debts': List<Map<String, dynamic>>.from(_debts),
        'budgets': List<Map<String, dynamic>>.from(_budgets),
        'notifications': List<Map<String, dynamic>>.from(_notifications),
        'savings': List<Map<String, dynamic>>.from(_savings),
        'import_history': List<Map<String, dynamic>>.from(_importHistory),
        'products': List<Map<String, dynamic>>.from(_products),
        'stock_movements': List<Map<String, dynamic>>.from(_stockMovements),
        'is_prototype_test_mode': _prototypeTestMode,
      };
    }
    if (path == '/products') {
      return {
        'products': List<Map<String, dynamic>>.from(_products),
        'stock_movements': List<Map<String, dynamic>>.from(_stockMovements),
      };
    }
    if (path == '/auth/me' || path == '/profile') return {'user': _profileMap};
    if (path == '/profiles') {
      return {
        'users': [_profileMap],
      };
    }
    if (path == '/receipts/signed-url') {
      throw const ApiException(
        501,
        'Bukti transaksi belum tersedia dalam penyimpanan lokal.',
      );
    }
    throw const ApiException(404, 'Data tidak ditemukan.');
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    await initialize();
    final payload = body ?? const <String, dynamic>{};
    if (path == '/auth/login') return _login(payload);
    if (path == '/auth/register') return _register(payload);
    if (path == '/auth/forgot-password') return _createPasswordReset(payload);
    if (path == '/auth/reset-password') return _resetPassword(payload);
    if (path == '/auth/change-password') return _changePassword(payload);
    if (path == '/category-templates') return _applyCategoryTemplates(payload);
    if (path == '/products') return _addProduct(payload);
    if (path == '/import-history') return _addImportHistory(payload);
    if (path == '/business-operations') {
      return _recordBusinessOperation(payload);
    }
    final contributionMatch = RegExp(
      r'^/savings/([^/]+)/contributions$',
    ).firstMatch(path);
    if (contributionMatch != null) {
      return _contributeSavings(contributionMatch.group(1)!, payload);
    }
    if (path == '/auth/logout') {
      await clearSession();
      return {'message': 'Berhasil keluar.'};
    }

    return _serialized(() async {
      if (path == '/transactions') {
        _validateCategoryDuplicateTransaction(payload);
        _transactions.insert(0, _tagTestData({'id': _id('tx'), ...payload}));
      } else if (path == '/categories') {
        final name = (payload['name'] as String).trim().toLowerCase();
        if (_categories.any(
          (item) => (item['name'] as String).trim().toLowerCase() == name,
        )) {
          throw const ApiException(422, 'Nama kategori sudah digunakan.');
        }
        _categories.add(_tagTestData({'id': _id('cat'), ...payload}));
      } else if (path == '/debts') {
        _debts.insert(0, _tagTestData({'id': _id('debt'), ...payload}));
      } else if (path == '/budgets') {
        _budgets.add(_tagTestData({'id': _id('budget'), ...payload}));
      } else if (path == '/savings') {
        _savings.add(
          _tagTestData({
            'id': _id('saving'),
            'target_name': payload['target_name'],
            'target_amount': payload['target_amount'],
            'current_amount': 0,
            'target_date': payload['target_date'],
          }),
        );
      } else {
        throw const ApiException(
          404,
          'Operasi tidak tersedia dalam mode lokal.',
        );
      }
      await _persistFinance();
      return {'message': 'Berhasil disimpan.'};
    });
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    await initialize();
    final payload = body ?? const <String, dynamic>{};
    if (path.startsWith('/products/')) {
      return _updateProduct(path.split('/').last, payload);
    }
    return _serialized(() async {
      if (path.startsWith('/transactions/')) {
        final id = path.split('/').last;
        final index = _transactions.indexWhere((item) => item['id'] == id);
        if (index < 0) {
          throw const ApiException(404, 'Transaksi tidak ditemukan.');
        }
        _validateCategoryDuplicateTransaction(payload);
        _transactions[index] = _tagTestData({
          'id': id,
          ...payload,
          if (_transactions[index]['test_tag'] != null)
            'test_tag': _transactions[index]['test_tag'],
        });
      } else if (path.startsWith('/categories/')) {
        final id = path.split('/').last;
        final index = _categories.indexWhere((item) => item['id'] == id);
        if (index < 0) {
          throw const ApiException(404, 'Kategori tidak ditemukan.');
        }
        final name = (payload['name'] as String).trim().toLowerCase();
        if (_categories.any(
          (item) =>
              item['id'] != id &&
              (item['name'] as String).trim().toLowerCase() == name,
        )) {
          throw const ApiException(422, 'Nama kategori sudah digunakan.');
        }
        _categories[index] = _tagTestData({
          'id': id,
          ...payload,
          if (_categories[index]['test_tag'] != null)
            'test_tag': _categories[index]['test_tag'],
        });
      } else if (path.startsWith('/profiles/') && path.endsWith('/role')) {
        return {'message': 'Role berhasil diperbarui dalam mode lokal.'};
      } else {
        throw const ApiException(404, 'Data tidak ditemukan.');
      }
      await _persistFinance();
      return {'message': 'Berhasil diperbarui.'};
    });
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    await initialize();
    if (path == '/business-profile') {
      final user = _currentUser;
      if (user == null) {
        throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
      }
      final profile = BusinessProfile.fromJson(body ?? const {});
      final category = businessCategoryOptions
          .where((item) => item.id == profile.categoryId)
          .firstOrNull;
      if (category == null ||
          !category.subcategories.contains(profile.subcategory) ||
          profile.costingMethod != 'weighted_average') {
        throw const ApiException(422, 'Pengaturan profil usaha tidak valid.');
      }
      return _serialized(() async {
        if (_prototypeTestMode) {
          _testBusinessProfile = {
            ..._testBusinessProfile,
            ...profile.toJson(),
            'test_tag': 'TEST_FINBIZ',
          };
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _testProfileKey(user.id),
            jsonEncode(_testBusinessProfile),
          );
          return {'message': 'Profil usaha TEST_FINBIZ berhasil diperbarui.'};
        }
        final index = _accounts.indexWhere((item) => item['id'] == user.id);
        if (index < 0) {
          throw const ApiException(404, 'Profil usaha tidak ditemukan.');
        }
        _accounts[index].addAll(profile.toJson());
        _profile = Map<String, dynamic>.from(_accounts[index]);
        await _persistAccounts();
        return {'message': 'Profil usaha berhasil diperbarui.'};
      });
    }
    if (path == '/profile') {
      final fullName = (body?['full_name'] as String?)?.trim();
      if (fullName == null || fullName.isEmpty) {
        throw const ApiException(422, 'Nama profil tidak boleh kosong.');
      }
      if (_currentUser == null) {
        throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
      }
      return _serialized(() async {
        if (_prototypeTestMode) {
          _testBusinessProfile = {
            ..._testBusinessProfile,
            'full_name': fullName,
            'test_tag': 'TEST_FINBIZ',
          };
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _testProfileKey(_currentUser!.id),
            jsonEncode(_testBusinessProfile),
          );
          return {'message': 'Profil TEST_FINBIZ berhasil diperbarui.'};
        }
        final index = _accounts.indexWhere(
          (item) => item['id'] == _currentUser!.id,
        );
        if (index < 0) throw const ApiException(404, 'Profil tidak ditemukan.');
        _accounts[index]['full_name'] = fullName;
        _profile = Map<String, dynamic>.from(_accounts[index]);
        await _persistAccounts();
        return {'message': 'Profil berhasil diperbarui.', 'user': _profileMap};
      });
    }
    throw const ApiException(404, 'Data tidak ditemukan.');
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
  }) async {
    await initialize();
    if (path.startsWith('/products/')) {
      return _deleteProduct(path.split('/').last);
    }
    return _serialized(() async {
      if (path.startsWith('/transactions/')) {
        _transactions.removeWhere((item) => item['id'] == path.split('/').last);
      } else if (path.startsWith('/categories/')) {
        final id = path.split('/').last;
        _categories.removeWhere((item) => item['id'] == id);
        for (final transaction in _transactions) {
          if (transaction['category_id'] == id) {
            transaction['category_id'] = null;
          }
        }
      } else if (path.startsWith('/debts/')) {
        _debts.removeWhere((item) => item['id'] == path.split('/').last);
      } else if (path.startsWith('/budgets/')) {
        _budgets.removeWhere((item) => item['id'] == path.split('/').last);
      } else if (path.startsWith('/savings/')) {
        _savings.removeWhere((item) => item['id'] == path.split('/').last);
      } else {
        throw const ApiException(404, 'Data tidak ditemukan.');
      }
      await _persistFinance();
      return {'message': 'Berhasil dihapus.'};
    });
  }

  Future<Map<String, dynamic>> upload(
    String path, {
    required Map<String, String> fields,
    required String fileField,
    required String fileName,
    required List<int> bytes,
  }) async {
    throw const ApiException(
      501,
      'Unggah bukti belum tersedia dalam penyimpanan lokal.',
    );
  }

  Future<Map<String, dynamic>> _register(Map<String, dynamic> body) async {
    final email = (body['email'] as String? ?? '').trim().toLowerCase();
    final password = body['password'] as String? ?? '';
    final fullName = (body['full_name'] as String? ?? '').trim();
    final phone = (body['phone'] as String? ?? '').trim();
    if (email == _prototypeEmail) {
      throw const ApiException(
        409,
        'Akun prototype hanya dapat digunakan jika sudah terdaftar.',
      );
    }
    if (!_validEmail(email) ||
        !_validPassword(password) ||
        fullName.isEmpty ||
        !_validPhone(phone)) {
      throw const ApiException(
        422,
        'Periksa nama, email, nomor HP, dan kekuatan kata sandi.',
      );
    }
    return _serialized(() async {
      if (_accounts.any(
        (item) => (item['email'] as String).toLowerCase() == email,
      )) {
        throw const ApiException(
          409,
          'Email sudah terdaftar pada perangkat ini.',
        );
      }
      final Map<String, dynamic> account = {
        'id': _id('user'),
        'email': email,
        'full_name': fullName,
        'phone': phone,
        'role': 'user',
        'password_hash': sha256.convert(utf8.encode(password)).toString(),
        'must_change_password': false,
      };
      _accounts.add(account);
      await _persistAccounts();
      _profile = Map<String, dynamic>.from(account);
      return {'token': 'local-session', 'user': account};
    });
  }

  Future<Map<String, dynamic>> _applyCategoryTemplates(
    Map<String, dynamic> body,
  ) async {
    final rows = body['categories'];
    if (rows is! List) {
      throw const ApiException(422, 'Template kategori tidak valid.');
    }
    return _serialized(() async {
      var added = 0;
      for (final raw in rows) {
        if (raw is! Map) {
          throw const ApiException(422, 'Data kategori template tidak valid.');
        }
        final category = Map<String, dynamic>.from(raw);
        final name = (category['name'] as String? ?? '').trim();
        final type = category['type'];
        if (name.isEmpty || (type != 'income' && type != 'expense')) {
          throw const ApiException(422, 'Data kategori template tidak valid.');
        }
        if (_categories.any(
          (item) =>
              (item['name'] as String).trim().toLowerCase() ==
              name.toLowerCase(),
        )) {
          continue;
        }
        _categories.add(
          _tagTestData({
            'id': _id('cat'),
            'name': name,
            'type': type,
            'icon_name': category['icon_name'] ?? 'category',
            'color_value': category['color_value'] ?? 0xFF008F52,
          }),
        );
        added++;
      }
      if (added > 0) await _persistFinance();
      return {'added': added};
    });
  }

  Future<Map<String, dynamic>> _addImportHistory(
    Map<String, dynamic> body,
  ) async {
    final fileName = (body['file_name'] as String? ?? '').trim();
    final fileHash = (body['file_hash'] as String? ?? '').trim();
    if (fileName.isEmpty || fileHash.isEmpty) {
      throw const ApiException(422, 'Informasi riwayat import tidak valid.');
    }
    return _serialized(() async {
      final record = _tagTestData({
        'id': _id('import'),
        ...body,
        'imported_at': DateTime.now().toIso8601String(),
      });
      _importHistory.insert(0, record);
      await _persistFinance();
      return {'record': record};
    });
  }

  Future<Map<String, dynamic>> _contributeSavings(
    String savingId,
    Map<String, dynamic> body,
  ) async {
    final amount = (body['amount'] as num?)?.toDouble();
    if (amount == null || !amount.isFinite || amount <= 0) {
      throw const ApiException(422, 'Jumlah setoran tidak valid.');
    }
    return _serialized(() async {
      final index = _savings.indexWhere((row) => row['id'] == savingId);
      if (index < 0) {
        throw const ApiException(404, 'Target tabungan tidak ditemukan.');
      }
      final target = _savings[index];
      final current = (target['current_amount'] as num? ?? 0).toDouble();
      final targetAmount = (target['target_amount'] as num).toDouble();
      if (current + amount > targetAmount) {
        throw const ApiException(422, 'Jumlah setoran melebihi target.');
      }
      _savings[index] = _tagTestData({
        ...target,
        'current_amount': current + amount,
      });
      await _persistFinance();
      return {'message': 'Setoran berhasil disimpan.'};
    });
  }

  Future<Map<String, dynamic>> _addProduct(Map<String, dynamic> body) async {
    _requireStockAccess();
    final product = _parseProduct(body);
    _validateProduct(product);
    return _serialized(() async {
      _ensureUniqueSku(product.sku);
      _validateRecipe(product);
      final saved = BusinessProduct(
        id: _id('product'),
        name: product.name.trim(),
        category: product.category.trim(),
        sku: product.sku.trim(),
        unit: product.unit.trim(),
        purchasePrice: product.purchasePrice,
        averageCost: product.purchasePrice,
        sellingPrice: product.sellingPrice,
        stock: product.stock,
        minimumStock: product.minimumStock,
        isRawMaterial: product.isRawMaterial,
        recipe: product.recipe,
        createdAt: DateTime.now(),
      );
      final savedRow = _tagTestData(saved.toJson());
      _products.add(savedRow);
      if (saved.stock > 0) {
        _addStockMovement(
          product: savedRow,
          type: 'opening',
          quantity: saved.stock,
          unitCost: saved.averageCost,
          date: saved.createdAt!,
          note: 'Stok awal',
        );
      }
      await _persistFinance();
      await _markExternalInventoryPending();
      return {'product': savedRow};
    });
  }

  Future<Map<String, dynamic>> _updateProduct(
    String id,
    Map<String, dynamic> body,
  ) async {
    _requireStockAccess();
    final product = _parseProduct(body);
    _validateProduct(product);
    return _serialized(() async {
      final index = _products.indexWhere((item) => item['id'] == id);
      if (index < 0) throw const ApiException(404, 'Produk tidak ditemukan.');
      _ensureUniqueSku(product.sku, exceptId: id);
      _validateRecipe(product, exceptId: id);
      final existing = BusinessProduct.fromJson(_products[index]);
      final saved = BusinessProduct(
        id: id,
        name: product.name.trim(),
        category: product.category.trim(),
        sku: product.sku.trim(),
        unit: product.unit.trim(),
        purchasePrice: product.purchasePrice,
        averageCost: existing.averageCost,
        sellingPrice: product.sellingPrice,
        stock: existing.stock,
        minimumStock: product.minimumStock,
        isRawMaterial: product.isRawMaterial,
        recipe: product.recipe,
        createdAt: existing.createdAt,
      );
      _products[index] = _tagTestData({
        ...saved.toJson(),
        if (_products[index]['test_tag'] != null)
          'test_tag': _products[index]['test_tag'],
      });
      await _persistFinance();
      await _markExternalInventoryPending();
      return {'product': saved.toJson()};
    });
  }

  Future<Map<String, dynamic>> _deleteProduct(String id) async {
    _requireStockAccess();
    return _serialized(() async {
      final index = _products.indexWhere((item) => item['id'] == id);
      if (index < 0) throw const ApiException(404, 'Produk tidak ditemukan.');
      final product = BusinessProduct.fromJson(_products[index]);
      if (product.stock > 0) {
        throw const ApiException(
          422,
          'Stok produk harus habis sebelum produk dapat dihapus.',
        );
      }
      if (_products.any(
        (item) => (item['recipe'] as List<dynamic>? ?? const []).any(
          (component) => (component as Map)['product_id'] == id,
        ),
      )) {
        throw const ApiException(
          422,
          'Produk masih digunakan sebagai bahan dalam resep produksi.',
        );
      }
      _products.removeAt(index);
      await _persistFinance();
      await _markExternalInventoryPending();
      return {'message': 'Produk berhasil dihapus.'};
    });
  }

  BusinessProduct _parseProduct(Map<String, dynamic> body) {
    try {
      return BusinessProduct.fromJson(body);
    } on FormatException {
      throw const ApiException(422, 'Data produk tidak valid.');
    } on TypeError {
      throw const ApiException(422, 'Data produk tidak valid.');
    }
  }

  void _validateProduct(BusinessProduct product) {
    if (product.name.trim().isEmpty ||
        product.unit.trim().isEmpty ||
        product.purchasePrice < 0 ||
        product.sellingPrice < 0 ||
        product.stock < 0 ||
        product.minimumStock < 0 ||
        !product.purchasePrice.isFinite ||
        !product.sellingPrice.isFinite ||
        !product.stock.isFinite ||
        !product.minimumStock.isFinite) {
      throw const ApiException(422, 'Periksa nama, harga, satuan, dan stok.');
    }
    if (product.isRawMaterial && product.recipe.isNotEmpty) {
      throw const ApiException(
        422,
        'Bahan baku tidak dapat memiliki komposisi resep.',
      );
    }
    final recipeIds = product.recipe.map((item) => item.productId).toList();
    if (recipeIds.toSet().length != recipeIds.length ||
        product.recipe.any(
          (item) => item.productId.isEmpty || item.quantity <= 0,
        )) {
      throw const ApiException(
        422,
        'Komposisi resep harus berisi bahan unik dengan jumlah positif.',
      );
    }
  }

  void _validateRecipe(BusinessProduct product, {String? exceptId}) {
    for (final component in product.recipe) {
      if (component.productId == exceptId) {
        throw const ApiException(
          422,
          'Produk tidak dapat menjadi bahan baku untuk resepnya sendiri.',
        );
      }
      final exists = _products.any(
        (item) =>
            item['id'] == component.productId &&
            item['id'] != exceptId &&
            item['is_raw_material'] == true,
      );
      if (!exists) {
        throw const ApiException(
          422,
          'Setiap bahan resep harus mengacu pada produk bahan baku yang tersedia.',
        );
      }
    }
  }

  void _ensureUniqueSku(String sku, {String? exceptId}) {
    final normalizedSku = sku.trim().toLowerCase();
    if (normalizedSku.isNotEmpty &&
        _products.any(
          (item) =>
              item['id'] != exceptId &&
              (item['sku'] as String? ?? '').trim().toLowerCase() ==
                  normalizedSku,
        )) {
      throw const ApiException(409, 'SKU sudah digunakan produk lain.');
    }
  }

  void _requireStockAccess() {
    if (_currentUser == null) {
      throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
    }
    if (_profileMap['business_stock_enabled'] != true) {
      throw const ApiException(
        403,
        'Aktifkan manajemen stok pada profil usaha terlebih dahulu.',
      );
    }
  }

  Future<Map<String, dynamic>> _recordBusinessOperation(
    Map<String, dynamic> body,
  ) async {
    final type = body['type'] as String? ?? '';
    const supportedTypes = {
      'sale',
      'purchase',
      'service_income',
      'expense',
      'sales_return',
      'purchase_return',
      'adjustment_in',
      'adjustment_out',
      'production',
    };
    if (!supportedTypes.contains(type)) {
      throw const ApiException(422, 'Jenis aktivitas usaha tidak valid.');
    }
    final stockOperation = type != 'service_income' && type != 'expense';
    if (stockOperation) _requireStockAccess();
    if (!stockOperation && _currentUser == null) {
      throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
    }

    final quantity = (body['quantity'] as num? ?? 0).toDouble();
    final unitPrice = (body['unit_price'] as num? ?? 0).toDouble();
    if (!quantity.isFinite ||
        !unitPrice.isFinite ||
        quantity <= 0 ||
        unitPrice < 0) {
      throw const ApiException(422, 'Jumlah dan harga aktivitas tidak valid.');
    }
    late final DateTime date;
    try {
      final dateValue = body['date'] as String? ?? '';
      final dateParts = RegExp(r'^(\d{4})-(\d{2})-(\d{2})')
          .firstMatch(dateValue);
      if (dateParts == null) {
        throw const FormatException();
      }
      final year = int.parse(dateParts.group(1)!);
      final month = int.parse(dateParts.group(2)!);
      final day = int.parse(dateParts.group(3)!);
      final normalizedDate = DateTime(year, month, day);
      if (year < 1 ||
          normalizedDate.year != year ||
          normalizedDate.month != month ||
          normalizedDate.day != day) {
        throw const FormatException();
      }
      date = DateTime.parse(dateValue);
    } on FormatException {
      throw const ApiException(422, 'Tanggal aktivitas tidak valid.');
    }
    final productId = body['product_id'] as String?;
    final categoryId = body['category_id'] as String?;
    final paymentMethod = (body['payment_method'] as String? ?? '').trim();
    final note = (body['note'] as String? ?? '').trim();
    final restockReturn = body['restock_return'] != false;

    final transactionType = switch (type) {
      'sale' || 'service_income' || 'purchase_return' => 'income',
      'purchase' || 'expense' || 'sales_return' => 'expense',
      'adjustment_out' => 'expense',
      _ => null,
    };
    final isCashTransaction = type != 'adjustment_out';
    if (transactionType != null && isCashTransaction) {
      _validateCategoryForOperation(categoryId, transactionType);
      if (paymentMethod.isEmpty) {
        throw const ApiException(422, 'Metode pembayaran wajib dipilih.');
      }
    }

    return _serialized(() async {
      final originalProducts = _products
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      final originalMovements = _stockMovements
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      final originalTransactions = _transactions
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      try {
        final productIndex = productId == null
            ? -1
            : _products.indexWhere((item) => item['id'] == productId);
        final needsProduct = type != 'service_income' && type != 'expense';
        if (needsProduct && productIndex < 0) {
          throw const ApiException(404, 'Produk tidak ditemukan.');
        }
        final product = productIndex < 0
            ? null
            : BusinessProduct.fromJson(_products[productIndex]);
        final transactionId = transactionType == null ? null : _id('tx');
        var amount = quantity * unitPrice;
        var hpp = 0.0;
        var purchaseReturnVariance = 0.0;
        var transactionTitle = note;
        final movementDate = date;

        switch (type) {
          case 'sale':
            if (unitPrice <= 0) {
              throw const ApiException(422, 'Harga jual harus lebih dari nol.');
            }
            if (product!.stock < quantity) {
              throw const ApiException(422, 'Stok produk tidak mencukupi.');
            }
            hpp = product.averageCost * quantity;
            _updateProductStock(productIndex, stock: product.stock - quantity);
            transactionTitle = 'Penjualan ${product.name}';
            _addStockMovement(
              product: _products[productIndex],
              type: 'sale_out',
              quantity: quantity,
              unitCost: product.averageCost,
              date: movementDate,
              note: note,
              transactionId: transactionId,
            );
          case 'purchase':
            if (unitPrice <= 0) {
              throw const ApiException(
                422,
                'Harga pembelian harus lebih dari nol.',
              );
            }
            final newStock = product!.stock + quantity;
            final newAverage =
                ((product.stock * product.averageCost) +
                    (quantity * unitPrice)) /
                newStock;
            _updateProductStock(
              productIndex,
              stock: newStock,
              purchasePrice: unitPrice,
              averageCost: newAverage,
            );
            transactionTitle = 'Pembelian ${product.name}';
            _addStockMovement(
              product: _products[productIndex],
              type: 'purchase_in',
              quantity: quantity,
              unitCost: unitPrice,
              date: movementDate,
              note: note,
              transactionId: transactionId,
            );
          case 'sales_return':
            if (unitPrice <= 0) {
              throw const ApiException(
                422,
                'Nilai retur harus lebih dari nol.',
              );
            }
            if (restockReturn) {
              hpp = product!.averageCost * quantity;
              _updateProductStock(
                productIndex,
                stock: product.stock + quantity,
              );
              _addStockMovement(
                product: _products[productIndex],
                type: 'sales_return_in',
                quantity: quantity,
                unitCost: product.averageCost,
                date: movementDate,
                note: note,
                transactionId: transactionId,
              );
            } else if (product == null) {
              throw const ApiException(404, 'Produk tidak ditemukan.');
            }
            transactionTitle = 'Retur penjualan ${product.name}';
          case 'purchase_return':
            if (product!.stock < quantity) {
              throw const ApiException(
                422,
                'Stok tidak cukup untuk retur pembelian.',
              );
            }
            if (unitPrice <= 0) {
              throw const ApiException(
                422,
                'Nilai retur harus lebih dari nol.',
              );
            }
            purchaseReturnVariance = amount - (product.averageCost * quantity);
            _updateProductStock(productIndex, stock: product.stock - quantity);
            transactionTitle = 'Retur pembelian ${product.name}';
            _addStockMovement(
              product: _products[productIndex],
              type: 'purchase_return_out',
              quantity: quantity,
              unitCost: product.averageCost,
              date: movementDate,
              note: note,
              transactionId: transactionId,
            );
          case 'adjustment_in':
            _updateProductStock(productIndex, stock: product!.stock + quantity);
            transactionTitle = 'Penyesuaian masuk ${product.name}';
            _addStockMovement(
              product: _products[productIndex],
              type: 'adjustment_in',
              quantity: quantity,
              unitCost: product.averageCost,
              date: movementDate,
              note: note,
            );
          case 'adjustment_out':
            if (product!.stock < quantity) {
              throw const ApiException(
                422,
                'Stok tidak cukup untuk penyesuaian keluar.',
              );
            }
            _updateProductStock(productIndex, stock: product.stock - quantity);
            transactionTitle = 'Penyesuaian keluar ${product.name}';
            _addStockMovement(
              product: _products[productIndex],
              type: 'adjustment_out',
              quantity: quantity,
              unitCost: product.averageCost,
              date: movementDate,
              note: note,
            );
            amount = quantity * product.averageCost;
            transactionTitle = 'Kerugian penyesuaian stok ${product.name}';
          case 'production':
            final output = product!;
            if (output.recipe.isEmpty) {
              throw const ApiException(
                422,
                'Tambahkan komposisi bahan pada produk sebelum mencatat produksi.',
              );
            }
            final componentRows =
                <({int index, BusinessProduct product, double quantity})>[];
            var productionCost = 0.0;
            for (final component in output.recipe) {
              final index = _products.indexWhere(
                (item) => item['id'] == component.productId,
              );
              if (index < 0) {
                throw const ApiException(
                  422,
                  'Bahan resep tidak lagi tersedia.',
                );
              }
              final material = BusinessProduct.fromJson(_products[index]);
              final used = component.quantity * quantity;
              if (material.stock < used) {
                throw ApiException(
                  422,
                  'Stok ${material.name} tidak cukup untuk produksi.',
                );
              }
              componentRows.add((
                index: index,
                product: material,
                quantity: used,
              ));
              productionCost += material.averageCost * used;
            }
            for (final component in componentRows) {
              _updateProductStock(
                component.index,
                stock: component.product.stock - component.quantity,
              );
              _addStockMovement(
                product: _products[component.index],
                type: 'production_consumption',
                quantity: component.quantity,
                unitCost: component.product.averageCost,
                date: movementDate,
                note: 'Bahan untuk ${output.name}',
              );
            }
            final updatedOutputStock = output.stock + quantity;
            final outputAverage =
                ((output.stock * output.averageCost) + productionCost) /
                updatedOutputStock;
            _updateProductStock(
              productIndex,
              stock: updatedOutputStock,
              averageCost: outputAverage,
            );
            transactionTitle = 'Produksi ${output.name}';
            _addStockMovement(
              product: _products[productIndex],
              type: 'production_output',
              quantity: quantity,
              unitCost: productionCost / quantity,
              date: movementDate,
              note: note,
            );
          case 'service_income':
          case 'expense':
            if (unitPrice <= 0) {
              throw const ApiException(
                422,
                'Nilai transaksi harus lebih dari nol.',
              );
            }
            amount = unitPrice;
            transactionTitle = note.isEmpty
                ? (type == 'service_income'
                      ? 'Pendapatan jasa'
                      : 'Biaya operasional')
                : note;
        }

        if (transactionType != null) {
          _transactions.insert(
            0,
            _tagTestData({
              'id': transactionId,
              'transaction_number': _transactionNumber(movementDate),
              'title': transactionTitle,
              'category_id': isCashTransaction ? categoryId : null,
              'amount': amount,
              'transaction_date': movementDate.toIso8601String().substring(
                0,
                10,
              ),
              'transaction_type': transactionType,
              'description': note,
              'activity_type': type,
              'quantity': quantity,
              'unit': body['unit'] as String? ?? product?.unit,
              'unit_price': unitPrice,
              'payment_method': isCashTransaction ? paymentMethod : 'Non-kas',
              'product_id': product?.id,
              'hpp': hpp,
              'is_cash': isCashTransaction,
            }),
          );
        }
        if (type == 'purchase_return' &&
            purchaseReturnVariance.abs() > 0.000001) {
          final isGain = purchaseReturnVariance > 0;
          _transactions.insert(
            0,
            _tagTestData({
              'id': _id('tx'),
              'transaction_number': _transactionNumber(movementDate),
              'title': 'Selisih retur pembelian ${product!.name}',
              'category_id': null,
              'amount': purchaseReturnVariance.abs(),
              'transaction_date': movementDate.toIso8601String().substring(
                0,
                10,
              ),
              'transaction_type': isGain ? 'income' : 'expense',
              'description': note,
              'activity_type': 'purchase_return_variance',
              'quantity': quantity,
              'unit': body['unit'] as String? ?? product.unit,
              'unit_price': 0,
              'payment_method': 'Non-kas',
              'product_id': product.id,
              'hpp': 0,
              'is_cash': false,
            }),
          );
        }
        await _persistFinance();
        await _markExternalInventoryPending();
        return {'message': 'Aktivitas usaha berhasil disimpan.'};
      } catch (_) {
        _replaceList(_products, originalProducts);
        _replaceList(_stockMovements, originalMovements);
        _replaceList(_transactions, originalTransactions);
        rethrow;
      }
    });
  }

  void _validateCategoryForOperation(String? categoryId, String type) {
    if (categoryId == null) {
      throw const ApiException(422, 'Pilih kategori transaksi.');
    }
    final category = _categories.where((item) => item['id'] == categoryId);
    if (category.isEmpty) {
      throw const ApiException(422, 'Kategori transaksi tidak ditemukan.');
    }
    if (category.first['type'] != type) {
      throw const ApiException(
        422,
        'Jenis kategori tidak sesuai dengan aktivitas.',
      );
    }
  }

  void _updateProductStock(
    int index, {
    required double stock,
    double? purchasePrice,
    double? averageCost,
  }) {
    final updated = Map<String, dynamic>.from(_products[index]);
    updated['stock'] = stock;
    if (purchasePrice != null) updated['purchase_price'] = purchasePrice;
    if (averageCost != null) updated['average_cost'] = averageCost;
    _products[index] = updated;
  }

  void _addStockMovement({
    required Map<String, dynamic> product,
    required String type,
    required double quantity,
    required double unitCost,
    required DateTime date,
    required String note,
    String? transactionId,
  }) {
    _stockMovements.insert(
      0,
      _tagTestData({
        'id': _id('movement'),
        'product_id': product['id'],
        'product_name': product['name'],
        'type': type,
        'quantity': quantity,
        'unit_cost': unitCost,
        'date': date.toIso8601String(),
        'note': note,
        'transaction_id': transactionId,
      }),
    );
  }

  String _transactionNumber(DateTime date) =>
      'FB-${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}-${date.microsecondsSinceEpoch % 1000000}';

  Future<Map<String, dynamic>> _login(Map<String, dynamic> body) async {
    final identifier = (body['email'] as String? ?? '').trim().toLowerCase();
    final email = identifier == _prototypeUsername
        ? _prototypeEmail
        : identifier;
    final password = body['password'] as String? ?? '';
    final account = _accounts
        .where((item) => (item['email'] as String).toLowerCase() == email)
        .firstOrNull;
    final hash = sha256.convert(utf8.encode(password)).toString();
    if (account == null || account['password_hash'] != hash) {
      throw const ApiException(401, 'Email atau kata sandi tidak sesuai.');
    }
    _profile = Map<String, dynamic>.from(account);
    return {'token': 'local-session', 'user': account};
  }

  Future<Map<String, dynamic>> _createPasswordReset(
    Map<String, dynamic> body,
  ) async {
    final email = (body['email'] as String? ?? '').trim().toLowerCase();
    if (!_validEmail(email)) {
      throw const ApiException(422, 'Masukkan alamat email yang valid.');
    }
    final account = _accounts
        .where((item) => (item['email'] as String).toLowerCase() == email)
        .firstOrNull;
    if (account == null) {
      throw const ApiException(
        404,
        'Tidak ada akun lokal dengan email tersebut.',
      );
    }
    final token = _id('reset');
    _passwordResetTokens[token] = email;
    return {'token': token};
  }

  Future<Map<String, dynamic>> _resetPassword(Map<String, dynamic> body) async {
    final email = (body['email'] as String? ?? '').trim().toLowerCase();
    final token = body['token'] as String? ?? '';
    final password = body['password'] as String? ?? '';
    if (!_validEmail(email) || !_validPassword(password)) {
      throw const ApiException(
        422,
        'Gunakan email valid dan kata sandi dengan minimal 8 karakter, huruf besar, huruf kecil, dan angka.',
      );
    }
    if (_passwordResetTokens[token] != email) {
      throw const ApiException(
        401,
        'Tautan reset tidak valid atau sudah digunakan.',
      );
    }
    return _serialized(() async {
      final index = _accounts.indexWhere(
        (item) => (item['email'] as String).toLowerCase() == email,
      );
      if (index < 0) {
        throw const ApiException(404, 'Akun lokal tidak ditemukan.');
      }
      _accounts[index]['password_hash'] = sha256
          .convert(utf8.encode(password))
          .toString();
      _passwordResetTokens.remove(token);
      await _persistAccounts();
      return {'message': 'Kata sandi berhasil diperbarui.'};
    });
  }

  Future<Map<String, dynamic>> _changePassword(
    Map<String, dynamic> body,
  ) async {
    final user = _currentUser;
    final password = body['password'] as String? ?? '';
    if (user == null) {
      throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
    }
    if (!_validPassword(password)) {
      throw const ApiException(
        422,
        'Kata sandi harus minimal 8 karakter, menggunakan huruf besar, huruf kecil, dan angka.',
      );
    }
    return _serialized(() async {
      final index = _accounts.indexWhere((item) => item['id'] == user.id);
      if (index < 0) {
        throw const ApiException(404, 'Akun lokal tidak ditemukan.');
      }
      _accounts[index]['password_hash'] = sha256
          .convert(utf8.encode(password))
          .toString();
      await _persistAccounts();
      return {'message': 'Kata sandi berhasil diperbarui.'};
    });
  }

  bool _validEmail(String email) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
  bool _validPassword(String password) =>
      password.length >= 8 &&
      RegExp(r'[A-Z]').hasMatch(password) &&
      RegExp(r'[a-z]').hasMatch(password) &&
      RegExp(r'[0-9]').hasMatch(password);
  bool _validPhone(String phone) =>
      RegExp(r'^\+?[0-9\s()-]{8,20}$').hasMatch(phone);

  Map<String, dynamic> get _profileMap {
    final profile = {
      ..._profile,
      if (_prototypeTestMode) ...{
        'business_name': '',
        'business_category_id': 'other',
        'business_subcategory': 'Lainnya',
        'business_custom_category': '',
        'business_stock_enabled': false,
        'business_costing_method': 'weighted_average',
        ..._testBusinessProfile,
      },
    };
    return {
      'id': profile['id'] ?? _currentUser?.id ?? 'local-user',
      'email': profile['email'] ?? _currentUser?.email ?? '',
      'username':
          profile['username'] ??
          (_isPrototypeAccount(_currentUser)
              ? _prototypeUsername
              : ((_currentUser?.email ?? '').split('@').first)),
      'full_name': profile['full_name'] ?? 'Pengguna FinBiz',
      'role': profile['role'] ?? 'user',
      'must_change_password': profile['must_change_password'] ?? false,
      'business_name': profile['business_name'] ?? '',
      'business_category_id': profile['business_category_id'] ?? 'other',
      'business_subcategory': profile['business_subcategory'] ?? 'Lainnya',
      'business_custom_category': profile['business_custom_category'] ?? '',
      'business_custom_categories':
          profile['business_custom_categories'] ?? const <String>[],
      'business_stock_enabled': profile['business_stock_enabled'] ?? false,
      'business_costing_method':
          profile['business_costing_method'] ?? 'weighted_average',
    };
  }

  Future<void> setSession({
    required String token,
    required AppUser user,
    bool rememberMe = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final userChanged = _currentUser?.id != user.id;
    _externalSession = false;
    _currentUser = user;
    if (_isPrototypeAccount(user)) {
      await _preparePrototypeAccount(prefs, user);
    }
    final testMode = prefs.getBool(_testModeKey(user.id)) ?? false;
    if (userChanged || _prototypeTestMode != testMode) {
      _prototypeTestMode = testMode;
      await _loadTestBusinessProfile(prefs);
      await _loadFinanceData(prefs, _activeFinanceKey);
    }
    _setCurrentUser(user);
    if (rememberMe) {
      await prefs.setString(
        _sessionKey,
        jsonEncode({'token': token, 'user_id': user.id}),
      );
    } else {
      await prefs.remove(_sessionKey);
    }
  }

  Future<void> setExternalSession({
    required AppUser? user,
    Map<String, dynamic>? profile,
    bool notify = true,
  }) async {
    await initialize();
    if (user == null) {
      await clearSession();
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final userChanged = _currentUser?.id != user.id || !_externalSession;
    _externalSession = true;
    _prototypeTestMode = false;
    _testBusinessProfile = {};
    _currentUser = user;
    final cachedProfile = prefs.getString(_externalProfileKey(user.id));
    _profile = profile != null
        ? Map<String, dynamic>.from(profile)
        : cachedProfile == null
        ? {'id': user.id, 'email': user.email, 'role': 'user'}
        : Map<String, dynamic>.from(jsonDecode(cachedProfile) as Map);
    if (userChanged) {
      await _loadFinanceData(prefs, _activeFinanceKey);
    }
    if (notify) _setCurrentUser(user);
  }

  void notifyExternalSession() {
    if (_externalSession) _sessionChanges.add(_currentUser);
  }

  Future<bool> importExternalWorkspace(Map<String, dynamic> workspace) async {
    final user = _currentUser;
    if (!_externalSession || user == null) {
      throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
    }
    final prefs = await SharedPreferences.getInstance();
    final hasPendingChanges = prefs.getBool(_externalSyncKey(user.id)) ?? false;
    _profile = Map<String, dynamic>.from(
      workspace['profile'] as Map? ?? const {},
    );
    await prefs.setString(_externalProfileKey(user.id), jsonEncode(_profile));
    if (!hasPendingChanges) {
      _replaceList(_products, workspace['products']);
      _replaceList(_stockMovements, workspace['stock_movements']);
      await _persistFinance(markExternalPending: false);
    }
    return hasPendingChanges;
  }

  Future<bool> importExternalFinance({
    required Map<String, dynamic> snapshot,
    required bool initialized,
  }) async {
    final user = _currentUser;
    if (!_externalSession || user == null) {
      throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
    }
    final prefs = await SharedPreferences.getInstance();
    final hasPendingChanges =
        prefs.getBool(_externalFinanceSyncKey(user.id)) ?? false;
    if (hasPendingChanges) return true;
    if (!initialized) {
      await prefs.setBool(_externalFinanceSyncKey(user.id), true);
      return true;
    }
    _replaceList(_categories, snapshot['categories']);
    _replaceList(_transactions, snapshot['transactions']);
    _replaceList(_debts, snapshot['debts']);
    _replaceList(_budgets, snapshot['budgets']);
    _replaceList(_notifications, snapshot['notifications']);
    _replaceList(_savings, snapshot['savings']);
    _replaceList(_importHistory, snapshot['import_history']);
    await _persistFinance(markExternalPending: false);
    return false;
  }

  Future<void> updateExternalProfile(Map<String, dynamic> profile) async {
    if (!_externalSession) return;
    _profile = {..._profile, ...profile};
    final userId = _currentUser?.id;
    if (userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_externalProfileKey(userId), jsonEncode(_profile));
  }

  Future<void> markExternalInventorySynced() async {
    final userId = _currentUser?.id;
    if (!_externalSession || userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_externalSyncKey(userId));
  }

  Future<void> markExternalFinanceSynced() async {
    final userId = _currentUser?.id;
    if (!_externalSession || userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_externalFinanceSyncKey(userId));
  }

  Future<bool> get hasExternalInventoryChanges async {
    final userId = _currentUser?.id;
    if (!_externalSession || userId == null) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_externalSyncKey(userId)) ?? false;
  }

  Future<bool> get hasExternalFinanceChanges async {
    final userId = _currentUser?.id;
    if (!_externalSession || userId == null) return false;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_externalFinanceSyncKey(userId)) ?? false;
  }

  Map<String, dynamic> get externalFinanceSnapshot => {
    'categories': List<Map<String, dynamic>>.from(_categories),
    'transactions': List<Map<String, dynamic>>.from(_transactions),
    'debts': List<Map<String, dynamic>>.from(_debts),
    'budgets': List<Map<String, dynamic>>.from(_budgets),
    'notifications': List<Map<String, dynamic>>.from(_notifications),
    'savings': List<Map<String, dynamic>>.from(_savings),
    'import_history': List<Map<String, dynamic>>.from(_importHistory),
  };

  List<BusinessProduct> get externalProducts =>
      _products.map(BusinessProduct.fromJson).toList();

  List<StockMovement> get externalStockMovements =>
      _stockMovements.map(StockMovement.fromJson).toList();

  Future<void> _markExternalInventoryPending() async {
    final userId = _currentUser?.id;
    if (!_externalSession || userId == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_externalSyncKey(userId), true);
  }

  String _externalSyncKey(String userId) => '$_externalSyncKeyPrefix$userId';
  String _externalProfileKey(String userId) =>
      '$_externalProfileKeyPrefix$userId';
  String _externalFinanceSyncKey(String userId) =>
      '$_externalFinanceSyncKeyPrefix$userId';

  void _setCurrentUser(AppUser? user) {
    _currentUser = user;
    _sessionChanges.add(user);
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    _profile = {};
    _testBusinessProfile = {};
    _prototypeTestMode = false;
    _externalSession = false;
    _clearFinance();
    _setCurrentUser(null);
  }

  void _validateCategoryDuplicateTransaction(Map<String, dynamic> body) {
    final categoryId = body['category_id'] as String?;
    if (categoryId != null &&
        !_categories.any((item) => item['id'] == categoryId)) {
      throw const ApiException(422, 'Kategori transaksi tidak valid.');
    }
  }

  Future<void> _persistAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accountsKey, jsonEncode(_accounts));
  }

  Future<void> _persistFinance({bool markExternalPending = true}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _activeFinanceKey,
      jsonEncode({
        'categories': _categories,
        'transactions': _transactions,
        'debts': _debts,
        'budgets': _budgets,
        'notifications': _notifications,
        'savings': _savings,
        'import_history': _importHistory,
        'products': _products,
        'stock_movements': _stockMovements,
      }),
    );
    final userId = _currentUser?.id;
    if (markExternalPending && _externalSession && userId != null) {
      await prefs.setBool(_externalFinanceSyncKey(userId), true);
    }
  }

  Map<String, dynamic> _tagTestData(Map<String, dynamic> row) => {
    ...row,
    if (_prototypeTestMode) 'test_tag': 'TEST_FINBIZ',
  };

  String _id(String prefix) => '$prefix-${_nextIdTimestamp()}';

  int _nextIdTimestamp() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _lastIdTimestamp = now > _lastIdTimestamp ? now : _lastIdTimestamp + 1;
    return _lastIdTimestamp;
  }

  Future<String> exportBackupJson() async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final userId = _currentUser?.id;
    final financeStorageKey = _externalSession
        ? _activeFinanceKey
        : _financeKey;
    final testFinance = userId == null
        ? null
        : prefs.getString('$_testFinanceKeyPrefix${userId}_v1');
    final testProfile = userId == null
        ? null
        : prefs.getString(_testProfileKey(userId));
    return jsonEncode({
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'accounts': _accounts.map((item) {
        final safe = Map<String, dynamic>.from(item);
        safe.remove('password_hash');
        return safe;
      }).toList(),
      'finance': jsonDecode(prefs.getString(financeStorageKey) ?? '{}'),
      if (userId != null)
        'prototype_test': {
          'account_id': userId,
          'enabled': _prototypeTestMode,
          'finance': jsonDecode(testFinance ?? '{}'),
          'business_profile': testProfile == null
              ? null
              : jsonDecode(testProfile),
          'production_backup_created':
              prefs.getString(_testBackupKey(userId)) != null,
        },
    });
  }

  Future<void> restoreBackupJson(String jsonText) async {
    await initialize();
    late final Map<String, dynamic> backup;
    try {
      backup = Map<String, dynamic>.from(jsonDecode(jsonText) as Map);
    } catch (_) {
      throw const ApiException(422, 'Format cadangan JSON tidak valid.');
    }
    final finance = backup['finance'];
    if (backup['version'] != 1 || finance is! Map) {
      throw const ApiException(
        422,
        'Versi atau struktur cadangan tidak didukung.',
      );
    }

    await _serialized(() async {
      final data = Map<String, dynamic>.from(finance);
      _replaceList(_categories, data['categories']);
      _replaceList(_transactions, data['transactions']);
      _replaceList(_debts, data['debts']);
      _replaceList(_budgets, data['budgets']);
      _replaceList(_notifications, data['notifications']);
      _replaceList(_savings, data['savings']);
      _replaceList(_importHistory, data['import_history']);
      if (data.containsKey('products')) {
        _replaceList(_products, data['products']);
      }
      if (data.containsKey('stock_movements')) {
        _replaceList(_stockMovements, data['stock_movements']);
      }
      await _persistFinance();
      await _markExternalInventoryPending();
    });
  }
}
