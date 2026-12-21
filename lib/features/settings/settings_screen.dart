import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:finbiz/core/theme/app_theme.dart';
import 'package:finbiz/core/providers/api_providers.dart';
import 'package:finbiz/core/widgets/finbiz_logo.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:finbiz/data/services/supabase_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref
        .watch(currentProfileProvider)
        .when(
          data: (value) => value,
          loading: () => null,
          error: (error, stackTrace) => null,
        );
    final financeState = ref.watch(financeRepositoryProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [FinBizLogo(size: 18), SizedBox(width: 12), Text('Profil')],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppTheme.primaryBlue.withValues(alpha: 0.1),
                  child: const Icon(
                    Icons.person_outline,
                    color: AppTheme.primaryBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile?.fullName.isNotEmpty == true
                            ? profile!.fullName
                            : 'Pengguna FinBiz',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        profile?.email ?? '',
                        style: const TextStyle(color: Colors.black54),
                      ),
                      Text(
                        'Username: ${profile?.username.isNotEmpty == true ? profile!.username : '-'}',
                        style: const TextStyle(color: Colors.black54),
                      ),
                      Text(
                        'Peran: ${profile?.role.name ?? 'user'}',
                        style: const TextStyle(color: Colors.black54),
                      ),
                      Text(
                        'Usaha: ${profile?.businessProfile.businessName.isNotEmpty == true ? '${profile!.businessProfile.businessName} · ${profile.businessProfile.categoryLabel}' : profile?.businessProfile.categoryLabel ?? 'Belum diatur'}',
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Ubah nama',
                  onPressed: () =>
                      _editName(context, ref, profile?.fullName ?? ''),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Icon(
                  SupabaseService.isConfigured
                      ? Icons.cloud_done_outlined
                      : Icons.storage_rounded,
                  color: AppTheme.primaryBlue,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        SupabaseService.isConfigured
                            ? 'Supabase dikonfigurasi'
                            : 'Perlindungan data aktif',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        !SupabaseService.isConfigured
                            ? 'Data tersimpan lokal di perangkat ini.'
                            : SupabaseService.lastSyncError == null
                            ? 'Profil, stok, dan data keuangan disinkronkan ke cloud per akun.'
                            : 'Sinkronisasi bermasalah: ${SupabaseService.lastSyncError}',
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SettingTile(
            title: 'Profil dan kategori usaha',
            subtitle: 'Sesuaikan template operasional FinBiz',
            icon: Icons.storefront_outlined,
            onTap: () => context.push('/business-category'),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 16, 4, 12),
            child: Text(
              'Modul lainnya',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ),
          _SettingTile(
            title: 'Aktivitas UMKM',
            subtitle: 'Pembelian, produksi, penjualan, retur, dan stok',
            icon: Icons.store_mall_directory_outlined,
            onTap: () => context.push('/business-activity'),
          ),
          _SettingTile(
            title: 'Kategori transaksi',
            subtitle: 'Kelola kategori pemasukan dan pengeluaran',
            icon: Icons.category_outlined,
            onTap: () => context.push('/categories'),
          ),
          _SettingTile(
            title: 'Utang dan piutang',
            subtitle: 'Kelola tagihan usaha',
            icon: Icons.account_balance_wallet_outlined,
            onTap: () => context.push('/debts'),
          ),
          _SettingTile(
            title: 'Anggaran',
            subtitle: 'Atur batas pengeluaran',
            icon: Icons.pie_chart_outline,
            onTap: () => context.push('/budgets'),
          ),
          _SettingTile(
            title: 'Tabungan',
            subtitle: 'Kelola target dan kontribusi',
            icon: Icons.savings_outlined,
            onTap: () => context.push('/savings'),
          ),
          _SettingTile(
            title: 'Riwayat stok',
            subtitle: 'Lihat barang masuk dan keluar',
            icon: Icons.history_outlined,
            onTap: () => context.push('/stock-history'),
          ),
          if (profile?.role.name == 'admin' || profile?.role.name == 'creator')
            _SettingTile(
              title: 'Pengguna',
              subtitle: 'Kelola akses akun',
              icon: Icons.people_outline_rounded,
              onTap: () => context.push('/admin/users'),
            ),
          if (profile?.role.name == 'creator')
            _SettingTile(
              title: 'Pengaturan sistem',
              subtitle: 'Konfigurasi aplikasi lokal',
              icon: Icons.tune_rounded,
              onTap: () => context.push('/creator/system'),
            ),
          _SettingTile(
            title: 'Zona waktu',
            subtitle: 'Asia/Jakarta',
            icon: Icons.schedule_outlined,
          ),
          _SettingTile(
            title: 'Mata uang',
            subtitle: 'IDR (Rupiah)',
            icon: Icons.attach_money_outlined,
          ),
          if (!SupabaseService.isConfigured)
            _PrototypeTestModeTile(
              enabled: financeState?.isPrototypeTestMode ?? false,
            ),
          _SettingTile(
            title: 'Cadangkan data JSON',
            subtitle: 'Simpan cadangan seluruh data keuangan lokal',
            icon: Icons.backup_outlined,
            onTap: () => _backupData(context, ref),
          ),
          _SettingTile(
            title: 'Pulihkan cadangan JSON',
            subtitle: 'Ganti data saat ini dari berkas cadangan',
            icon: Icons.restore_outlined,
            onTap: () => _restoreData(context, ref),
          ),
          _SettingTile(
            title: 'Impor data Excel',
            subtitle: 'Unduh template, validasi, dan impor workbook .xlsx',
            icon: Icons.table_view_outlined,
            onTap: () => context.push('/excel-import'),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppTheme.error),
              title: const Text('Keluar'),
              subtitle: const Text('Akhiri sesi akun FinBiz ini'),
              onTap: () async {
                try {
                  await ref.read(authServiceProvider).signOut();
                  if (context.mounted) context.go('/login');
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(authErrorMessage(error))),
                    );
                  }
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String currentName,
  ) async {
    final controller = TextEditingController(text: currentName);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ubah nama profil'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nama lengkap'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(context, controller.text.trim());
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null) return;
    try {
      await ref.read(authServiceProvider).updateFullName(name);
      ref.invalidate(currentProfileProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(authErrorMessage(error))));
      }
    }
  }

  static Future<void> _backupData(BuildContext context, WidgetRef ref) async {
    try {
      final jsonText = await ref
          .read(financeRepositoryProvider.notifier)
          .exportBackupJson();
      final result = await FilePicker.platform.saveFile(
        dialogTitle: 'Simpan cadangan FinBiz',
        fileName:
            'finbiz_backup_${DateTime.now().toIso8601String().substring(0, 10)}.json',
        bytes: Uint8List.fromList(utf8.encode(jsonText)),
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result == null
                  ? 'Penyimpanan dibatalkan.'
                  : 'Cadangan berhasil disimpan.',
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(financeErrorMessage(error))));
      }
    }
  }

  static Future<void> _restoreData(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pulihkan cadangan?'),
        content: const Text(
          'Data saat ini akan diganti dengan isi berkas cadangan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Pulihkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
      );
      if (result == null || result.files.single.bytes == null) return;
      await ref
          .read(financeRepositoryProvider.notifier)
          .restoreBackupJson(utf8.decode(result.files.single.bytes!));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cadangan berhasil dipulihkan.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(financeErrorMessage(error))));
      }
    }
  }
}

class _PrototypeTestModeTile extends ConsumerStatefulWidget {
  const _PrototypeTestModeTile({required this.enabled});

  final bool enabled;

  @override
  ConsumerState<_PrototypeTestModeTile> createState() =>
      _PrototypeTestModeTileState();
}

class _PrototypeTestModeTileState
    extends ConsumerState<_PrototypeTestModeTile> {
  bool _switching = false;

  @override
  Widget build(BuildContext context) => Card(
    child: SwitchListTile.adaptive(
      value: widget.enabled,
      onChanged: _switching ? null : _changeMode,
      title: const Text('Data simulasi TEST_FINBIZ'),
      subtitle: const Text(
        'Pisahkan transaksi uji, stok, kategori, dan profil usaha dari data utama.',
      ),
      secondary: const Icon(Icons.science_outlined),
    ),
  );

  Future<void> _changeMode(bool enabled) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          enabled ? 'Aktifkan mode TEST_FINBIZ?' : 'Kembali ke data utama?',
        ),
        content: Text(
          enabled
              ? 'FinBiz menyimpan snapshot data utama sebelum beralih. Data uji akan memakai penyimpanan terpisah, diberi label TEST_FINBIZ, dan tetap tersimpan saat Anda kembali ke data utama.'
              : 'Perubahan selanjutnya akan memakai data utama. Data TEST_FINBIZ tetap tersimpan terpisah dan tidak dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Lanjutkan'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _switching = true);
    try {
      await ref
          .read(financeRepositoryProvider.notifier)
          .setPrototypeTestMode(enabled);
      ref.invalidate(currentProfileProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enabled
                  ? 'Mode TEST_FINBIZ aktif. Data utama tetap terpisah.'
                  : 'Data utama aktif. Data TEST_FINBIZ tetap tersimpan.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(financeErrorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.primaryBlue.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppTheme.primaryBlue),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(color: Colors.black54),
          ),
          trailing: onTap == null
              ? null
              : const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      ),
    );
  }
}
