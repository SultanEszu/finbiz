import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:finbiz/data/models/business_models.dart';
import 'package:finbiz/data/services/api_client.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('akun prototype memakai profil dan penyimpanan TEST_FINBIZ persisten per akun', () async {
    const prototypePassword = 'Finbiz123';
    final passwordHash = sha256
        .convert(utf8.encode(prototypePassword))
        .toString();
    SharedPreferences.setMockInitialValues({
      'finbiz_accounts_v1': jsonEncode([
        {
          'id': 'prototype-account',
          'email': 'siqqidaye@gmail.com',
          'full_name': 'Akun Prototype',
          'phone': '08123456789',
          'role': 'user',
          'password_hash': passwordHash,
          'must_change_password': false,
        },
      ]),
      'finbiz_finance_v1': jsonEncode({
        'categories': [
          {
            'id': 'main-category',
            'name': 'Data Utama',
            'type': 'income',
            'icon_name': 'store',
            'color_value': 0xFF008F52,
          },
        ],
      }),
    });
    final client = ApiClient.instance;
    await client.initialize();
    final auth = AuthService(client);

    await auth.signIn(
      email: 'siqqidaye@gmail.com',
      password: prototypePassword,
    );

    expect(client.isPrototypeTestMode, isTrue);
    var profile = await auth.getProfile();
    expect(profile?.username, 'siqqid');
    expect(profile?.email, 'siqqidaye@gmail.com');
    expect(profile?.businessProfile.businessName, 'Rumah Makan Minang Test');
    expect(profile?.businessProfile.categoryId, 'culinary');
    expect(profile?.businessProfile.subcategory, 'Rumah Makan Padang');
    expect(profile?.businessProfile.stockEnabled, isTrue);

    final prefs = await SharedPreferences.getInstance();
    final accountId = auth.currentUser!.id;
    expect(prefs.getString('finbiz_pretest_backup_${accountId}_v1'), isNotNull);
    expect(prefs.getString('finbiz_finance_test_${accountId}_v1'), isNotNull);

    await client.post(
      '/categories',
      body: {
        'name': 'Prototype only',
        'type': 'income',
        'icon_name': 'store',
        'color_value': 0xFF008F52,
      },
    );
    await auth.signOut();
    await auth.signIn(email: 'siqqid', password: prototypePassword);

    profile = await auth.getProfile();
    expect(profile?.username, 'siqqid');
    final testFinance = await client.get('/finance');
    expect(
      (testFinance['categories'] as List<dynamic>).any(
        (row) => (row as Map)['name'] == 'Prototype only',
      ),
      isTrue,
    );
    expect(
      (testFinance['categories'] as List<dynamic>).every(
        (row) => (row as Map)['test_tag'] == 'TEST_FINBIZ',
      ),
      isTrue,
    );
    expect(
      jsonDecode(
        prefs.getString('finbiz_finance_v1')!,
      )['categories'][0]['name'],
      'Data Utama',
    );
    final storedAccount =
        (jsonDecode(
              prefs.getString('finbiz_accounts_v1')!,
            ) as List<dynamic>).single
            as Map<String, dynamic>;
    expect(storedAccount['password_hash'], passwordHash);
    expect(storedAccount['username'], 'siqqid');
  });

  test('profil usaha mempertahankan kategori khusus saat diserialisasi', () {
    const profile = BusinessProfile(
      categoryId: 'other',
      subcategory: 'Lainnya',
      customCategory: 'Usaha Katering',
      customCategories: ['Usaha Katering', 'Kerajinan'],
    );

    expect(BusinessProfile.fromJson(profile.toJson()).customCategories, [
      'Usaha Katering',
      'Kerajinan',
    ]);
  });
}
