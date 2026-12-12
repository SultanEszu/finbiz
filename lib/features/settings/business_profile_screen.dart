import 'package:finbiz/core/providers/api_providers.dart';
import 'package:finbiz/core/theme/app_colors.dart';
import 'package:finbiz/data/models/business_models.dart';
import 'package:finbiz/data/models/user_profile.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:finbiz/data/services/auth_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class BusinessProfileScreen extends ConsumerWidget {
  const BusinessProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Kategori UMKM')),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Profil usaha gagal dimuat.'),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref.invalidate(currentProfileProvider),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        ),
        data: (user) => user == null
            ? const Center(child: Text('Profil akun tidak tersedia.'))
            : _BusinessProfileForm(
                key: ValueKey(user.id),
                user: user,
                initialProfile: user.businessProfile,
              ),
      ),
    );
  }
}

class _BusinessProfileForm extends ConsumerStatefulWidget {
  const _BusinessProfileForm({
    required this.user,
    required this.initialProfile,
    super.key,
  });

  final UserProfile user;
  final BusinessProfile initialProfile;

  @override
  ConsumerState<_BusinessProfileForm> createState() =>
      _BusinessProfileFormState();
}

class _BusinessProfileFormState extends ConsumerState<_BusinessProfileForm> {
  late final TextEditingController _businessNameController;
  late final TextEditingController _customCategoryController;
  late String _categoryId;
  late String _subcategory;
  late bool _stockEnabled;
  late List<String> _customCategories;
  bool _isSaving = false;
  String? _errorMessage;

  BusinessCategoryOption get _category => businessCategoryOptions.firstWhere(
    (category) => category.id == _categoryId,
    orElse: () => businessCategoryOptions.last,
  );

  @override
  void initState() {
    super.initState();
    _businessNameController = TextEditingController(
      text: widget.initialProfile.businessName,
    );
    _categoryId = widget.initialProfile.categoryId;
    _subcategory = widget.initialProfile.subcategory;
    _stockEnabled = widget.initialProfile.stockEnabled;
    _customCategories = [...widget.initialProfile.customCategories];
    _customCategoryController = TextEditingController(
      text: widget.initialProfile.customCategory,
    );
  }

  @override
  void dispose() {
    _businessNameController.dispose();
    _customCategoryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final template =
        businessTemplates[_categoryId] ?? businessTemplates['other']!;
    final subcategories = _category.subcategories;
    if (!subcategories.contains(_subcategory)) {
      _subcategory = subcategories.first;
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(
                  widget.user.username.isEmpty
                      ? widget.user.fullName
                      : '@${widget.user.username}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(widget.user.email),
                trailing: const Icon(Icons.verified_user_outlined),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sesuaikan FinBiz dengan usaha Anda',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Pilihan ini adalah template awal yang dapat disesuaikan. Mengubah jenis usaha tidak menghapus transaksi maupun stok.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _businessNameController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama usaha',
                        hintText: 'Contoh: Rumah Makan Minang Test',
                        prefixIcon: Icon(Icons.store_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _categoryId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Kategori usaha',
                        prefixIcon: Icon(Icons.storefront_outlined),
                      ),
                      items: businessCategoryOptions
                          .map(
                            (category) => DropdownMenuItem(
                              value: category.id,
                              child: Text(category.label),
                            ),
                          )
                          .toList(),
                      onChanged: _isSaving
                          ? null
                          : (value) {
                              if (value == null) return;
                              setState(() {
                                _categoryId = value;
                                _subcategory = businessCategoryOptions
                                    .firstWhere((item) => item.id == value)
                                    .subcategories
                                    .first;
                              });
                            },
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      key: ValueKey(_categoryId),
                      initialValue: _subcategory,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Subkategori usaha',
                        prefixIcon: Icon(Icons.category_outlined),
                      ),
                      items: subcategories
                          .map(
                            (subcategory) => DropdownMenuItem(
                              value: subcategory,
                              child: Text(subcategory),
                            ),
                          )
                          .toList(),
                      onChanged: _isSaving
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _subcategory = value);
                              }
                            },
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Kategori khusus',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _isSaving ? null : _addCustomCategory,
                          icon: const Icon(Icons.add),
                          label: const Text('Tambah'),
                        ),
                      ],
                    ),
                    if (_customCategories.isEmpty)
                      const Text(
                        'Belum ada kategori khusus.',
                        style: TextStyle(color: AppColors.textSecondary),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: _customCategories
                            .map(
                              (category) => ChoiceChip(
                                label: Text(category),
                                selected:
                                    _categoryId == 'other' &&
                                    _customCategoryController.text == category,
                                onSelected: (selected) {
                                  if (selected) {
                                    setState(() {
                                      _categoryId = 'other';
                                      _subcategory = 'Lainnya';
                                      _customCategoryController.text = category;
                                    });
                                  }
                                },
                              ),
                            )
                            .toList(),
                      ),
                    if (_categoryId == 'other') ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: _customCategoryController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Nama jenis usaha',
                          hintText: 'Contoh: jasa dekorasi acara',
                          prefixIcon: Icon(Icons.edit_outlined),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: _stockEnabled,
                      onChanged: _isSaving
                          ? null
                          : (value) => setState(() => _stockEnabled = value),
                      title: const Text('Aktifkan manajemen stok'),
                      subtitle: const Text(
                        'Simpan produk, stok, bahan baku, dan riwayat pergerakan barang.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.emerald.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Template operasional',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Aktivitas: ${template.operationalActivities.join(' · ')}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Satuan produk: ${template.units.join(', ')}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Metode HPP: rata-rata tertimbang bergerak.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _isSaving ? null : _save,
                        child: _isSaving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Simpan profil usaha'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addCustomCategory() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tambah kategori usaha'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nama kategori'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(context, value);
            },
            child: const Text('Tambah'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    if (_customCategories.any(
      (item) => item.toLowerCase() == name.toLowerCase(),
    )) {
      setState(() => _errorMessage = 'Kategori tersebut sudah tersedia.');
      return;
    }
    setState(() {
      _customCategories.add(name);
      _categoryId = 'other';
      _subcategory = 'Lainnya';
      _customCategoryController.text = name;
      _errorMessage = null;
    });
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (_categoryId == 'other' &&
        _customCategoryController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Nama jenis usaha wajib diisi.');
      return;
    }
    final profile = BusinessProfile(
      businessName: _businessNameController.text.trim(),
      categoryId: _categoryId,
      subcategory: _subcategory,
      customCategory: _customCategoryController.text.trim(),
      customCategories: List<String>.unmodifiable(_customCategories),
      stockEnabled: _stockEnabled,
    );
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authServiceProvider).updateBusinessProfile(profile);
      await ref
          .read(financeRepositoryProvider.notifier)
          .applyBusinessTemplate(profile);
      ref.invalidate(currentProfileProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Profil disimpan. Template ditambahkan tanpa menghapus kategori lama.',
            ),
          ),
        );
        context.pop();
      }
    } catch (error) {
      if (mounted) setState(() => _errorMessage = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
