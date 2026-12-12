import 'package:finbiz/data/models/app_user.dart';
import 'package:finbiz/data/services/api_client.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'mock account registration, login, reset, and logout work locally',
    () async {
      SharedPreferences.setMockInitialValues({});
      final client = ApiClient.instance;
      await client.initialize();
      final auth = AuthService(client);

      expect(client.currentUser, isNull);
      await auth.register(
        email: 'usaha@example.com',
        password: 'Finbiz123',
        fullName: 'Pemilik Usaha',
        phone: '+628123456789',
      );
      expect(client.currentUser, isA<AppUser>());

      await auth.signOut();
      expect(client.currentUser, isNull);
      await expectLater(
        auth.signIn(email: 'usaha@example.com', password: 'Salah123'),
        throwsA(isA<ApiException>()),
      );

      final resetResult = await auth.sendPasswordReset('usaha@example.com');
      expect(resetResult.emailSent, isFalse);
      final token = resetResult.simulationToken!;
      await auth.resetPassword(
        email: 'usaha@example.com',
        token: token,
        password: 'BaruFinbiz123',
      );
      await auth.signIn(
        email: 'usaha@example.com',
        password: 'BaruFinbiz123',
        rememberMe: false,
      );
      expect(client.currentUser?.email, 'usaha@example.com');
      expect(
        (await SharedPreferences.getInstance()).getString('finbiz_session_v1'),
        isNull,
      );

      await auth.signOut();
      await expectLater(
        auth.resetPassword(
          email: 'usaha@example.com',
          token: token,
          password: 'Finbiz123',
        ),
        throwsA(isA<ApiException>()),
      );
    },
  );
}
