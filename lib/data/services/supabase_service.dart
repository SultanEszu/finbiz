import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/supabase_config.dart';
import '../models/app_user.dart';
import '../models/business_models.dart';
import '../models/user_profile.dart';
import 'api_client.dart';

class SupabaseService {
  SupabaseService();

  static SupabaseClient? _client;
  static Object? lastSyncError;

  static bool get isConfigured => SupabaseConfig.isConfigured;

  static void markSyncSuccessful() {
    lastSyncError = null;
  }

  static void markSyncFailed(Object error) {
    lastSyncError = error;
  }

  static SupabaseClient get client {
    final value = _client;
    if (value == null) {
      throw StateError('Supabase belum diinisialisasi.');
    }
    return value;
  }

  static AppUser? get currentUser {
    final user = _client?.auth.currentUser;
    if (user == null) return null;
    return AppUser(id: user.id, email: user.email ?? '');
  }

  static Stream<AppUser?> get authStateChanges {
    if (!isConfigured) return ApiClient.instance.authStateChanges;
    return client.auth.onAuthStateChange.map((state) {
      final user = state.session?.user;
      return user == null
          ? null
          : AppUser(id: user.id, email: user.email ?? '');
    });
  }

  static Future<void> initialize() async {
    await SupabaseConfig.load();
    if (SupabaseConfig.hasPartialConfiguration) {
      throw StateError(
        'Isi SUPABASE_URL dan SUPABASE_PUBLISHABLE_KEY, atau kosongkan keduanya.',
      );
    }
    if (!isConfigured) return;
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
    _client = Supabase.instance.client;
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    try {
      return await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on AuthException catch (error) {
      throw ApiException(401, error.message);
    }
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required String phone,
  }) async {
    try {
      return await client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': fullName.trim(), 'phone': phone.trim()},
      );
    } on AuthException catch (error) {
      throw ApiException(422, error.message);
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      final redirectTo = SupabaseConfig.authRedirectUrl;
      await client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: redirectTo.isEmpty ? null : redirectTo,
      );
    } on AuthException catch (error) {
      throw ApiException(422, error.message);
    }
  }

  Future<void> resetPassword({
    required String email,
    required String token,
    required String password,
  }) async {
    try {
      await client.auth.verifyOTP(
        email: email.trim(),
        token: token,
        type: OtpType.recovery,
      );
      await client.auth.updateUser(UserAttributes(password: password));
    } on AuthException catch (error) {
      throw ApiException(422, error.message);
    }
  }

  Future<void> changePassword(String password) async {
    try {
      await client.auth.updateUser(UserAttributes(password: password));
    } on AuthException catch (error) {
      throw ApiException(422, error.message);
    }
  }

  Future<void> signOut() async {
    try {
      await client.auth.signOut();
    } on AuthException catch (error) {
      throw ApiException(500, error.message);
    }
  }

  Future<UserProfile?> getProfile() async {
    final user = client.auth.currentUser;
    if (user == null) return null;

    final row = await _databaseCall(
      () => client
          .from('finbiz_profiles')
          .select()
          .eq('id', user.id)
          .maybeSingle(),
    );
    if (row == null) {
      throw const ApiException(
        404,
        'Profil Supabase belum tersedia. Jalankan supabase/schema.sql.',
      );
    }
    final businessProfile = row['business_profile'];
    return UserProfile.fromJson({
      'id': user.id,
      'email': user.email ?? '',
      'full_name': row['full_name'] ?? '',
      'role': row['role'] ?? 'user',
      'username': row['username'] ?? '',
      if (businessProfile is Map) ...Map<String, dynamic>.from(businessProfile),
    });
  }

  Future<void> updateBusinessProfile(BusinessProfile profile) async {
    final user = _requireUser();
    final updated = await _databaseCall(
      () => client
          .from('finbiz_profiles')
          .update({'business_profile': profile.toJson()})
          .eq('id', user.id)
          .select('id')
          .maybeSingle(),
    );
    if (updated == null) {
      throw const ApiException(
        404,
        'Profil Supabase belum tersedia. Jalankan supabase/schema.sql.',
      );
    }
  }

  Future<void> updateFullName(String fullName) async {
    final user = _requireUser();
    final updated = await _databaseCall(
      () => client
          .from('finbiz_profiles')
          .update({'full_name': fullName.trim()})
          .eq('id', user.id)
          .select('id')
          .maybeSingle(),
    );
    if (updated == null) {
      throw const ApiException(
        404,
        'Profil Supabase belum tersedia. Jalankan supabase/schema.sql.',
      );
    }
  }

  Future<Map<String, dynamic>> getWorkspace() async {
    final user = _requireUser();
    final profile = await getProfile();
    final inventory = await _databaseCall(
      () => client
          .from('finbiz_inventory')
          .select('products, stock_movements')
          .eq('user_id', user.id)
          .maybeSingle(),
    );
    final finance = await _databaseCall(
      () => client
          .from('finbiz_finance')
          .select('data, initialized')
          .eq('user_id', user.id)
          .maybeSingle(),
    );
    if (inventory == null) {
      throw const ApiException(
        404,
        'Inventaris Supabase belum tersedia. Jalankan supabase/schema.sql.',
      );
    }
    if (finance == null) {
      throw const ApiException(
        404,
        'Data keuangan Supabase belum tersedia. Jalankan supabase/schema.sql.',
      );
    }
    return {
      'profile': {
        'id': profile!.id,
        'email': profile.email,
        'full_name': profile.fullName,
        'role': profile.role.name,
        'username': profile.username,
        ...profile.businessProfile.toJson(),
      },
      'products': inventory['products'] ?? const [],
      'stock_movements': inventory['stock_movements'] ?? const [],
      'finance': Map<String, dynamic>.from(finance['data'] as Map),
      'finance_initialized': finance['initialized'] == true,
    };
  }

  Future<void> saveInventory({
    required List<BusinessProduct> products,
    required List<StockMovement> stockMovements,
  }) async {
    final user = _requireUser();
    await _databaseCall(() async {
      await client.from('finbiz_inventory').upsert({
        'user_id': user.id,
        'products': products.map((product) => product.toJson()).toList(),
        'stock_movements': stockMovements
            .map((movement) => movement.toJson())
            .toList(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');
    });
  }

  Future<void> saveFinance(Map<String, dynamic> snapshot) async {
    final user = _requireUser();
    await _databaseCall(() async {
      await client.from('finbiz_finance').upsert({
        'user_id': user.id,
        'data': snapshot,
        'initialized': true,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');
    });
  }

  Future<void> importFinBizWorkspace({
    required BusinessProfile profile,
    required List<BusinessProduct> products,
    required List<StockMovement> stockMovements,
    required Map<String, dynamic> finance,
  }) async {
    _requireUser();
    await _databaseCall<void>(() async {
      await client.rpc(
        'import_finbiz_workspace',
        params: {
          'p_business_profile': profile.toJson(),
          'p_products': products.map((product) => product.toJson()).toList(),
          'p_stock_movements': stockMovements
              .map((movement) => movement.toJson())
              .toList(),
          'p_finance': finance,
        },
      );
    });
  }

  Future<T> _databaseCall<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on PostgrestException catch (error) {
      final message =
          error.code == 'PGRST202' &&
              error.message.contains('import_finbiz_workspace')
          ? 'Fungsi impor workbook belum tersedia di Supabase. Jalankan ulang '
                'supabase/schema.sql di SQL Editor, lalu coba impor kembali.'
          : error.message;
      final exception = ApiException(
        error.code == '42501' ? 403 : 500,
        message,
      );
      markSyncFailed(exception);
      throw exception;
    }
  }

  AppUser _requireUser() {
    final user = currentUser;
    if (user == null) {
      throw const ApiException(401, 'Silakan masuk terlebih dahulu.');
    }
    return user;
  }
}
