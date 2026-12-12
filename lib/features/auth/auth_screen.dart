import 'package:finbiz/core/theme/app_colors.dart';
import 'package:finbiz/core/widgets/finbiz_logo.dart';
import 'package:finbiz/core/providers/api_providers.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:finbiz/data/services/supabase_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum AuthScreenMode { login, register, forgotPassword }

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({required this.mode, super.key});

  final AuthScreenMode mode;

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;
  bool _rememberMe = false;
  String? _errorMessage;
  String? _infoMessage;
  PasswordResetRequestResult? _resetResult;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  String get _title => switch (widget.mode) {
    AuthScreenMode.login => 'Selamat datang kembali',
    AuthScreenMode.register => 'Mulai bersama FinBiz',
    AuthScreenMode.forgotPassword => 'Pulihkan akun Anda',
  };

  String get _subtitle => switch (widget.mode) {
    AuthScreenMode.login => 'Masuk untuk mengelola keuangan bisnis Anda.',
    AuthScreenMode.register =>
      'Buat akun untuk mulai mengatur bisnis lebih baik.',
    AuthScreenMode.forgotPassword =>
      'Masukkan email akun Anda untuk memulai reset kata sandi.',
  };

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _infoMessage = null;
      _resetResult = null;
    });

    try {
      final service = ref.read(authServiceProvider);
      if (widget.mode == AuthScreenMode.login) {
        await service.signIn(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          rememberMe: _rememberMe,
        );
        if (mounted) context.go('/dashboard');
      } else if (widget.mode == AuthScreenMode.register) {
        final signedIn = await service.register(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          fullName: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
        );
        if (signedIn && mounted) {
          context.go('/dashboard');
        } else if (mounted) {
          setState(
            () => _infoMessage = 'Akun berhasil dibuat. Periksa email untuk verifikasi sebelum masuk.',
          );
        }
      } else {
        final result = await service.sendPasswordReset(
          _emailController.text.trim(),
        );
        if (!mounted) return;
        setState(() => _resetResult = result);
      }
    } catch (error) {
      if (mounted) setState(() => _errorMessage = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openSimulatedResetLink() {
    final token = _resetResult?.simulationToken;
    if (token == null) return;
    context.go(
      Uri(
        path: '/reset-password',
        queryParameters: {
          'email': _emailController.text.trim(),
          'token': token,
        },
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: FinBizLogo(size: 30)),
                  const SizedBox(height: 32),
                  Text(
                    _title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.mode == AuthScreenMode.forgotPassword &&
                                !SupabaseService.isConfigured)
                              _demoNotice(
                                'Mode demo lokal',
                                'Email tidak dikirim. Setelah permintaan diproses, Anda dapat membuka tautan reset simulasi di aplikasi.',
                              ),
                            if (widget.mode == AuthScreenMode.register) ...[
                              TextFormField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.name],
                                decoration: const InputDecoration(
                                  labelText: 'Nama lengkap',
                                  prefixIcon: Icon(Icons.person_outline),
                                ),
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? 'Nama lengkap wajib diisi.'
                                    : null,
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [
                                  AutofillHints.telephoneNumber,
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Nomor HP',
                                  hintText: '08xxxxxxxxxx',
                                  prefixIcon: Icon(Icons.phone_outlined),
                                ),
                                validator: (value) =>
                                    value == null ||
                                        !RegExp(r'^\+?[0-9\s()-]{8,20}$')
                                            .hasMatch(value.trim())
                                    ? 'Masukkan nomor HP yang valid.'
                                    : null,
                              ),
                              const SizedBox(height: 14),
                            ],
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction:
                                  widget.mode == AuthScreenMode.forgotPassword
                                  ? TextInputAction.done
                                  : TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              decoration: InputDecoration(
                                labelText: widget.mode == AuthScreenMode.login
                                    ? SupabaseService.isConfigured
                                          ? 'Email'
                                          : 'Email atau username'
                                    : 'Email',
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                              validator: (value) {
                                final email = value?.trim() ?? '';
                                if (widget.mode == AuthScreenMode.login &&
                                    !SupabaseService.isConfigured &&
                                    email.toLowerCase() == 'siqqid') {
                                  return null;
                                }
                                return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                        .hasMatch(email)
                                    ? null
                                    : 'Masukkan alamat email yang valid.';
                              },
                            ),
                            if (widget.mode !=
                                AuthScreenMode.forgotPassword) ...[
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                textInputAction:
                                    widget.mode == AuthScreenMode.register
                                    ? TextInputAction.next
                                    : TextInputAction.done,
                                autofillHints:
                                    widget.mode == AuthScreenMode.login
                                    ? const [AutofillHints.password]
                                    : const [AutofillHints.newPassword],
                                decoration: InputDecoration(
                                  labelText: 'Kata sandi',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? 'Tampilkan kata sandi'
                                        : 'Sembunyikan kata sandi',
                                    onPressed: () => setState(
                                      () =>
                                          _obscurePassword = !_obscurePassword,
                                    ),
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Kata sandi wajib diisi.';
                                  }
                                  if (widget.mode == AuthScreenMode.register &&
                                      !_validPassword(value)) {
                                    return 'Minimal 8 karakter, huruf besar, huruf kecil, dan angka.';
                                  }
                                  return null;
                                },
                              ),
                            ],
                            if (widget.mode == AuthScreenMode.register) ...[
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _confirmationController,
                                obscureText: _obscureConfirmation,
                                textInputAction: TextInputAction.done,
                                decoration: InputDecoration(
                                  labelText: 'Konfirmasi kata sandi',
                                  prefixIcon: const Icon(Icons.lock_reset),
                                  suffixIcon: IconButton(
                                    tooltip: _obscureConfirmation
                                        ? 'Tampilkan kata sandi'
                                        : 'Sembunyikan kata sandi',
                                    onPressed: () => setState(
                                      () => _obscureConfirmation =
                                          !_obscureConfirmation,
                                    ),
                                    icon: Icon(
                                      _obscureConfirmation
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                validator: (value) =>
                                    value != _passwordController.text
                                    ? 'Konfirmasi kata sandi belum sama.'
                                    : null,
                              ),
                            ],
                            if (widget.mode == AuthScreenMode.login &&
                                !SupabaseService.isConfigured)
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: const Text('Ingat saya'),
                                value: _rememberMe,
                                onChanged: (value) => setState(
                                  () => _rememberMe = value ?? false,
                                ),
                              ),
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 12),
                              _demoNotice(
                                'Tidak dapat melanjutkan',
                                _errorMessage!,
                                isError: true,
                              ),
                            ],
                            if (_infoMessage != null) ...[
                              const SizedBox(height: 12),
                              _demoNotice('Informasi akun', _infoMessage!),
                            ],
                            const SizedBox(height: 18),
                            SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: _isLoading ? null : _submit,
                                child: _isLoading
                                    ? const SizedBox(
                                        height: 21,
                                        width: 21,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(switch (widget.mode) {
                                        AuthScreenMode.login => 'Masuk',
                                        AuthScreenMode.register => 'Buat akun',
                                        AuthScreenMode.forgotPassword =>
                                          'Kirim Link Reset',
                                      }),
                              ),
                            ),
                            if (_resetResult != null) ...[
                              const SizedBox(height: 16),
                              _demoNotice(
                                _resetResult!.emailSent
                                    ? 'Tautan reset dikirim'
                                    : 'Permintaan reset diproses',
                                _resetResult!.emailSent
                                    ? 'Periksa email Anda untuk membuka tautan reset.'
                                    : 'Tidak ada email yang dikirim. Tautan reset simulasi tersedia di aplikasi.',
                              ),
                              if (_resetResult!.simulationToken != null) ...[
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: _openSimulatedResetLink,
                                  icon: const Icon(Icons.open_in_new),
                                  label: const Text(
                                    'Buka simulasi tautan reset',
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (widget.mode == AuthScreenMode.login) ...[
                    TextButton(
                      onPressed: () => context.go('/forgot-password'),
                      child: const Text('Lupa Password?'),
                    ),
                    TextButton(
                      onPressed: () => context.go('/register'),
                      child: const Text('Belum punya akun? Daftar'),
                    ),
                  ] else if (widget.mode == AuthScreenMode.register)
                    TextButton(
                      onPressed: () => context.go('/login'),
                      child: const Text('Sudah punya akun? Masuk'),
                    )
                  else
                    TextButton(
                      onPressed: () => context.go('/login'),
                      child: const Text('Kembali ke halaman masuk'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _validPassword(String password) =>
      password.length >= 8 &&
      RegExp(r'[A-Z]').hasMatch(password) &&
      RegExp(r'[a-z]').hasMatch(password) &&
      RegExp(r'[0-9]').hasMatch(password);

  Widget _demoNotice(String title, String message, {bool isError = false}) {
    final color = isError ? AppColors.error : AppColors.emerald;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.info_outline,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
