import 'package:finbiz/app/app.dart';
import 'package:finbiz/data/services/api_client.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'E2E: user opens Smart Import from settings and sees import actions',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final client = ApiClient.instance;
      await client.initialize();
      await AuthService(client).register(
        email: 'smart-import-e2e@example.com',
        password: 'Finbiz123',
        fullName: 'Smart Import E2E',
        phone: '08123456789',
      );

      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const FinBizApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pengaturan').last);
      await tester.pumpAndSettle();

      final importTile = find.text('Impor data Excel');
      await tester.scrollUntilVisible(
        importTile,
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();

      expect(importTile, findsOneWidget);
      await tester.tap(importTile);
      await tester.pumpAndSettle();

      expect(find.text('Impor workbook FinBiz'), findsOneWidget);
      expect(find.text('Unduh template'), findsOneWidget);
      expect(find.text('Pilih file .xlsx'), findsOneWidget);
      expect(find.text('Riwayat impor'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
