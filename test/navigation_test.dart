import 'package:finbiz/app/app.dart';
import 'package:finbiz/data/services/api_client.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:flutter/material.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('mobile navigation opens the business category page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final client = ApiClient.instance;
    await client.initialize();
    await AuthService(client).register(
      email: 'navigation@example.com',
      password: 'Finbiz123',
      fullName: 'Navigation Test',
      phone: '08123456789',
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const FinBizApp());
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Kategori UMKM'), findsOneWidget);
    await tester.tap(find.text('Kategori UMKM'));
    await tester.pumpAndSettle();

    expect(find.text('Kategori khusus'), findsOneWidget);
    expect(find.text('navigation@example.com'), findsOneWidget);
  });
}
