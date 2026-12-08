import '../models/business_models.dart';
import '../models/app_user.dart';
import '../models/user_profile.dart';
import 'api_client.dart';

class PasswordResetRequestResult {
  const PasswordResetRequestResult({
    required this.emailSent,
    this.simulationToken,
  });

  final bool emailSent;
  final String? simulationToken;
}

abstract interface class AuthRepository {
  Stream<AppUser?> get authStateChanges;
  AppUser? get currentUser;

  Future<void> signIn({
    required String email,
    required String password,
    bool rememberMe = false,
  });
  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  });
  Future<PasswordResetRequestResult> sendPasswordReset(String email);
  Future<void> resetPassword({
    required String email,
    required String token,
    required String password,
  });
  Future<void> changePassword(String password);
  Future<void> updateFullName(String fullName);
  Future<void> updateBusinessProfile(BusinessProfile profile);
  Future<void> setUserRole(String userId, UserRole role);
  Future<void> createManagedUser({
    required String email,
    required String password,
    required String fullName,
  });
  Future<void> deleteManagedUser(String userId);
  Future<void> signOut();
  Future<UserProfile?> getProfile();
  Future<List<UserProfile>> getProfiles();
}

class AuthService implements AuthRepository {
  AuthService(this._client);

  final ApiClient _client;

  @override
  Stream<AppUser?> get authStateChanges => _client.authStateChanges;

  @override
  AppUser? get currentUser => _client.currentUser;

  @override
  Future<void> signIn({
    required String email,
    required String password,
    bool rememberMe = false,
  }) async {
    final response = await _client.post(
      '/auth/login',
      body: {
        'email': email.trim(),
        'password': password,
        'remember_me': rememberMe,
      },
    );
    await _saveSession(response, rememberMe: rememberMe);
  }

  @override
  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    final response = await _client.post(
      '/auth/register',
      body: {
        'email': email.trim(),
        'password': password,
        'full_name': fullName.trim(),
        'phone': phone.trim(),
      },
    );
    await _saveSession(response);
  }

  @override
  Future<PasswordResetRequestResult> sendPasswordReset(String email) async {
    final response = await _client.post(
      '/auth/forgot-password',
      body: {'email': email.trim()},
    );
    return PasswordResetRequestResult(
      emailSent: false,
      simulationToken: response['token'] as String,
    );
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String token,
    required String password,
  }) async {
    await _client.post(
      '/auth/reset-password',
      body: {'email': email, 'token': token, 'password': password},
    );
  }

  @override
  Future<void> changePassword(String password) async {
    await _client.post('/auth/change-password', body: {'password': password});
  }

  @override
  Future<List<UserProfile>> getProfiles() async {
    final response = await _client.get('/profiles');
    final users = response['users'] as List<dynamic>;
    return users
        .map(
          (row) => UserProfile.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  }

  @override
  Future<void> updateFullName(String fullName) async {
    await _client.patch('/profile', body: {'full_name': fullName.trim()});
  }

  @override
  Future<void> updateBusinessProfile(BusinessProfile profile) async {
    await _client.patch('/business-profile', body: profile.toJson());
  }

  @override
  Future<void> setUserRole(String userId, UserRole role) async {
    await _client.put('/profiles/$userId/role', body: {'role': role.name});
  }

  @override
  Future<void> createManagedUser({
    required String email,
    required String password,
    required String fullName,
  }) async {
    await _client.post(
      '/managed-users',
      body: {
        'email': email.trim(),
        'password': password,
        'full_name': fullName.trim(),
      },
    );
  }

  @override
  Future<void> deleteManagedUser(String userId) async {
    await _client.delete('/managed-users/$userId');
  }

  @override
  Future<void> signOut() async {
    await _client.post('/auth/logout');
  }

  @override
  Future<UserProfile?> getProfile() async {
    if (currentUser == null) return null;
    final response = await _client.get('/auth/me');
    return UserProfile.fromJson(
      Map<String, dynamic>.from(response['user'] as Map),
    );
  }

  Future<void> _saveSession(
    Map<String, dynamic> response, {
    bool rememberMe = true,
  }) async {
    final user = AppUser.fromJson(
      Map<String, dynamic>.from(response['user'] as Map),
    );
    await _client.setSession(
      token: response['token'] as String,
      user: user,
      rememberMe: rememberMe,
    );
  }
}

enum ProfileFailureKind {
  databaseNotReady,
  missingProfile,
  invalidRole,
  profilePermissionDenied,
  creatorProvisioningRequired,
  profileUnavailable,
}

class ProfileUnavailableException implements Exception {
  const ProfileUnavailableException(this.kind);

  final ProfileFailureKind kind;
}

ProfileUnavailableException profileFailureFromApi(ApiException error) {
  final kind = switch (error.statusCode) {
    403 => ProfileFailureKind.profilePermissionDenied,
    404 => ProfileFailureKind.missingProfile,
    409 => ProfileFailureKind.creatorProvisioningRequired,
    422 => ProfileFailureKind.invalidRole,
    500 || 503 => ProfileFailureKind.databaseNotReady,
    _ => ProfileFailureKind.profileUnavailable,
  };
  return ProfileUnavailableException(kind);
}

String authErrorMessage(Object error) {
  if (error is ProfileUnavailableException) {
    return switch (error.kind) {
      ProfileFailureKind.databaseNotReady =>
        'Data lokal FinBiz belum dapat dimuat. Periksa penyimpanan perangkat.',
      ProfileFailureKind.missingProfile => 'Autentikasi berhasil, tetapi profil pengguna belum tersedia. Minta pengelola memeriksa provisioning profil.',
      ProfileFailureKind.invalidRole => 'Profil ditemukan, tetapi role tidak valid. Minta Creator memeriksa role akun melalui proses administrasi.',
      ProfileFailureKind.profilePermissionDenied => 'Autentikasi berhasil, tetapi akses ke profil ditolak. Minta pengelola memeriksa izin akun.',
      ProfileFailureKind.creatorProvisioningRequired =>
        'Akun Creator belum diprovisikan oleh administrator.',
      ProfileFailureKind.profileUnavailable => 'Sesi login aktif, tetapi profil tidak dapat diverifikasi. Periksa penyimpanan lokal.',
    };
  }
  if (error is ApiException) {
    if (error.statusCode == 401) return 'Email atau kata sandi tidak sesuai.';
    if (error.statusCode == 403) {
      return 'Anda tidak memiliki izin untuk operasi ini.';
    }
    if (error.statusCode == 404) return 'Data yang diminta tidak ditemukan.';
    if (error.statusCode == 401) return error.message;
    if (error.statusCode == 409 || error.statusCode == 422) {
      return error.message;
    }
    if (error.statusCode >= 500) {
      return 'Data FinBiz mengalami kendala. Periksa penyimpanan lokal.';
    }
    return error.message;
  }
  if (error is FormatException) return 'Data FinBiz tidak valid atau rusak.';
  return 'Terjadi kesalahan pada penyimpanan lokal. Periksa data dan coba lagi.';
}
