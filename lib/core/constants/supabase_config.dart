import 'dart:convert';

import 'package:flutter/services.dart';

class SupabaseConfig {
  SupabaseConfig._();

  static String _url = const String.fromEnvironment('SUPABASE_URL');
  static String _publishableKey = const String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static String _authRedirectUrl = const String.fromEnvironment(
    'SUPABASE_AUTH_REDIRECT_URL',
  );

  static String get url => _url.trim();
  static String get publishableKey => _publishableKey.trim();
  static String get authRedirectUrl {
    final configured = _authRedirectUrl.trim();
    if (configured.isNotEmpty) return configured;
    final base = Uri.base;
    if (base.scheme == 'http' || base.scheme == 'https') {
      return base.resolve('/reset-password').toString();
    }
    return '';
  }

  static bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;
  static bool get hasPartialConfiguration =>
      url.isEmpty != publishableKey.isEmpty;

  static Future<void> load() async {
    final raw = await rootBundle.loadString('assets/config/app_config.json');
    final values = jsonDecode(raw) as Map<String, dynamic>;
    if (_url.isEmpty) {
      _url = values['SUPABASE_URL'] as String? ?? '';
    }
    if (_publishableKey.isEmpty) {
      _publishableKey = values['SUPABASE_PUBLISHABLE_KEY'] as String? ?? '';
    }
    if (_authRedirectUrl.isEmpty) {
      _authRedirectUrl = values['SUPABASE_AUTH_REDIRECT_URL'] as String? ?? '';
    }
  }
}
