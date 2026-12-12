import '../models/business_models.dart';
import '../models/app_user.dart';
import '../models/user_profile.dart';
import 'api_client.dart';
import 'supabase_service.dart';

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
  Future<bool> register({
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
  AuthService(this._client) : _supabase = SupabaseService();

  final ApiClient _client;
  final SupabaseService _supabase;

  @override
  Stream<AppUser?> get authStateChanges => SupabaseService.isConfigured
      ? SupabaseService.authStateChanges
      : _client.authStateChanges;

  @override
  AppUser? get currentUser => SupabaseService.isConfigured
      ? SupabaseService.currentUser
      : _client.currentUser;

  @override
  Future<void> signIn({
    required String email,
    required String password,
    bool rememberMe = false,
  }) async {
    if (SupabaseService.isConfigured) {
      final response = await _supabase.signIn(email: email, password: password);
      final user = response.user;
      if (user == null) {
        throw const ApiException(401, 'Sesi Supabase tidak tersedia.');
      }
      await _activateSupabaseUser(
        AppUser(id: user.id, email: user.email ?? email.trim()),
      );
      return;
    }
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
  Future<bool> register({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    if (SupabaseService.isConfigured) {
      final response = await _supabase.signUp(
        email: email,
        password: password,
        fullName: fullName,
        phone: phone,
      );
      final user = response.user;
      if (user == null) {
        throw const ApiException(500, 'Supabase tidak mengembalikan akun.');
      }
      if (response.session == null) return false;
      await _activateSupabaseUser(
        AppUser(id: user.id, email: user.email ?? email.trim()),
      );
      return true;
    }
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
    return true;
  }

  Future<void> restoreSupabaseSession() async {
    if (!SupabaseService.isConfigured) return;
    final user = SupabaseService.currentUser;
    if (user == null) {
      await _client.clearSession();
      return;
    }
    await _client.setExternalSession(user: user, notify: false);
    try {
      await _syncSupabaseWorkspace(user);
    } catch (error) {
      SupabaseService.markSyncFailed(error);
    } finally {
      _client.notifyExternalSession();
    }
  }

  @override
  Future<PasswordResetRequestResult> sendPasswordReset(String email) async {
    if (SupabaseService.isConfigured) {
      await _supabase.sendPasswordReset(email);
      return const PasswordResetRequestResult(emailSent: true);
    }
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
    if (SupabaseService.isConfigured) {
      await _supabase.resetPassword(
        email: email,
        token: token,
        password: password,
      );
      return;
    }
    await _client.post(
      '/auth/reset-password',
      body: {'email': email, 'token': token, 'password': password},
    );
  }

  @override
  Future<void> changePassword(String password) async {
    if (SupabaseService.isConfigured) {
      await _supabase.changePassword(password);
      return;
    }
    await _client.post('/auth/change-password', body: {'password': password});
  }

  @override
  Future<List<UserProfile>> getProfiles() async {
    if (SupabaseService.isConfigured) {
      throw const ApiException(
        501,
        'Pengelolaan akun hanya tersedia melalui backend administrasi.',
      );
    }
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
    if (SupabaseService.isConfigured) {
      await _supabase.updateFullName(fullName);
      SupabaseService.markSyncSuccessful();
      final user = currentUser;
      if (user != null) {
        await _client.updateExternalProfile({
          'id': user.id,
          'email': user.email,
          'full_name': fullName.trim(),
        });
      }
      return;
    }
    await _client.patch('/profile', body: {'full_name': fullName.trim()});
  }

  @override
  Future<void> updateBusinessProfile(BusinessProfile profile) async {
    if (SupabaseService.isConfigured) {
      await _supabase.updateBusinessProfile(profile);
      SupabaseService.markSyncSuccessful();
      final user = currentUser;
      if (user != null) {
        await _client.updateExternalProfile({
          'id': user.id,
          'email': user.email,
          ...profile.toJson(),
        });
      }
      return;
    }
    await _client.patch('/business-profile', body: profile.toJson());
  }

  @override
  Future<void> setUserRole(String userId, UserRole role) async {
    if (SupabaseService.isConfigured) {
      throw const ApiException(
        501,
        'Perubahan role membutuhkan backend administrasi tepercaya.',
      );
    }
    await _client.put('/profiles/$userId/role', body: {'role': role.name});
  }

  @override
  Future<void> createManagedUser({
    required String email,
    required String password,
    required String fullName,
  }) async {
    if (SupabaseService.isConfigured) {
      throw const ApiException(
        501,
        'Pembuatan akun admin membutuhkan backend administrasi tepercaya.',
      );
    }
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
    if (SupabaseService.isConfigured) {
      throw const ApiException(
        501,
        'Penghapusan akun admin membutuhkan backend administrasi tepercaya.',
      );
    }
    await _client.delete('/managed-users/$userId');
  }

  @override
  Future<void> signOut() async {
    if (SupabaseService.isConfigured) {
      await _supabase.signOut();
      await _client.clearSession();
      return;
    }
    await _client.post('/auth/logout');
  }

  @override
  Future<UserProfile?> getProfile() async {
    if (currentUser == null) return null;
    if (SupabaseService.isConfigured) {
      final profile = await _supabase.getProfile();
      if (profile != null) {
        await _client.updateExternalProfile({
          'id': profile.id,
          'email': profile.email,
          'full_name': profile.fullName,
          'role': profile.role.name,
          'username': profile.username,
          ...profile.businessProfile.toJson(),
        });
      }
      return profile;
    }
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

  Future<void> _activateSupabaseUser(AppUser user) async {
    final workspace = await _supabase.getWorkspace();
    await _client.setExternalSession(
      user: user,
      profile: Map<String, dynamic>.from(workspace['profile'] as Map),
      notify: false,
    );
    await _applySupabaseWorkspace(workspace);
    _client.notifyExternalSession();
  }

  Future<void> _syncSupabaseWorkspace(AppUser user) async {
    final workspace = await _supabase.getWorkspace();
    await _client.setExternalSession(
      user: user,
      profile: Map<String, dynamic>.from(workspace['profile'] as Map),
      notify: false,
    );
    await _applySupabaseWorkspace(workspace);
  }

  Future<void> _applySupabaseWorkspace(Map<String, dynamic> workspace) async {
    final inventoryPending = await _client.importExternalWorkspace(workspace);
    final financePending = await _client.importExternalFinance(
      snapshot: Map<String, dynamic>.from(workspace['finance'] as Map),
      initialized: workspace['finance_initialized'] as bool? ?? false,
    );
    if (inventoryPending) {
      await _supabase.saveInventory(
        products: _client.externalProducts,
        stockMovements: _client.externalStockMovements,
      );
      await _client.markExternalInventorySynced();
    }
    if (financePending) {
      await _supabase.saveFinance(_client.externalFinanceSnapshot);
      await _client.markExternalFinanceSynced();
    }
    SupabaseService.markSyncSuccessful();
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
      ProfileFailureKind.databaseNotReady => 'Data profil belum dapat dimuat. Periksa koneksi Supabase dan jalankan supabase/schema.sql.',
      ProfileFailureKind.missingProfile => 'Autentikasi berhasil, tetapi profil pengguna belum tersedia. Minta pengelola memeriksa provisioning profil.',
      ProfileFailureKind.invalidRole => 'Profil ditemukan, tetapi role tidak valid. Minta Creator memeriksa role akun melalui proses administrasi.',
      ProfileFailureKind.profilePermissionDenied => 'Autentikasi berhasil, tetapi akses ke profil ditolak. Minta pengelola memeriksa izin akun.',
      ProfileFailureKind.creatorProvisioningRequired =>
        'Akun Creator belum diprovisikan oleh administrator.',
      ProfileFailureKind.profileUnavailable => 'Sesi login aktif, tetapi profil tidak dapat diverifikasi. Periksa koneksi Supabase.',
    };
  }
  if (error is ApiException) {
    if (error.statusCode == 401) return 'Email atau kata sandi tidak sesuai.';
    if (error.statusCode == 403) {
      return 'Anda tidak memiliki izin untuk operasi ini.';
    }
    if (error.statusCode == 404) return 'Data yang diminta tidak ditemukan.';
    if (error.statusCode == 409 || error.statusCode == 422) {
      return error.message;
    }
    if (error.statusCode >= 500) {
      return error.message;
    }
    return error.message;
  }
  if (error is FormatException) return 'Data FinBiz tidak valid atau rusak.';
  if (SupabaseService.isConfigured) {
    return 'Tidak dapat terhubung ke Supabase. Periksa koneksi dan konfigurasi project.';
  }
  return 'Terjadi kesalahan pada penyimpanan lokal. Periksa data dan coba lagi.';
}
