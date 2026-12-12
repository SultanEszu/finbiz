import 'package:finbiz/core/providers/api_providers.dart';
import 'package:finbiz/core/theme/app_colors.dart';
import 'package:finbiz/data/models/business_models.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _searchController = TextEditingController();
  String _filter = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finance = ref.watch(financeRepositoryProvider);
    final business = ref.watch(currentProfileProvider).value?.businessProfile;
    final enabled = business?.stockEnabled ?? false;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Produk & stok'),
        actions: [
          IconButton(
            tooltip: 'Riwayat stok',
            onPressed: () => context.push('/stock-history'),
            icon: const Icon(Icons.history_rounded),
          ),
          IconButton(
            tooltip: 'Catat aktivitas',
            onPressed: () => context.push('/business-activity'),
            icon: const Icon(Icons.point_of_sale_outlined),
          ),
        ],
      ),
      floatingActionButton: enabled
          ? FloatingActionButton.extended(
              onPressed: () => _openEditor(context),
              icon: const Icon(Icons.add),
              label: const Text('Produk'),
            )
          : null,
      body: !enabled
          ? _disabledState(context)
          : finance.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Data produk gagal dimuat.'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref
                          .read(financeRepositoryProvider.notifier)
                          .refresh(),
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
              data: (state) {
                final query = _searchController.text.trim().toLowerCase();
                final products = state.products.where((product) {
                  final matchesQuery =
                      query.isEmpty ||
                      product.name.toLowerCase().contains(query) ||
                      product.sku.toLowerCase().contains(query) ||
                      product.category.toLowerCase().contains(query);
                  final matchesFilter = switch (_filter) {
                    'low' => product.isLowStock,
                    'empty' => product.isOutOfStock,
                    _ => true,
                  };
                  return matchesQuery && matchesFilter;
                }).toList();
                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(financeRepositoryProvider.notifier).refresh(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    children: [
                      _InventorySummary(
                        productCount: state.products.length,
                        value: state.inventoryValue,
                        lowStockCount: state.lowStockProductCount,
                        outOfStockCount: state.outOfStockProductCount,
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () => context.push('/business-activity'),
                        icon: const Icon(Icons.add_shopping_cart_outlined),
                        label: const Text(
                          'Catat penjualan, pembelian, atau produksi',
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Cari nama, SKU, atau kategori',
                        ),
                      ),
                      const SizedBox(height: 10),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'all', label: Text('Semua')),
                          ButtonSegment(value: 'low', label: Text('Menipis')),
                          ButtonSegment(value: 'empty', label: Text('Habis')),
                        ],
                        selected: {_filter},
                        onSelectionChanged: (value) =>
                            setState(() => _filter = value.first),
                      ),
                      const SizedBox(height: 14),
                      if (products.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              state.products.isEmpty
                                  ? 'Belum ada produk. Tambahkan produk atau bahan baku pertama Anda.'
                                  : 'Tidak ada produk yang cocok dengan pencarian ini.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        )
                      else
                        ...products.map(
                          (product) => _ProductCard(
                            product: product,
                            onEdit: () => _openEditor(
                              context,
                              product: product,
                              availableProducts: state.products,
                            ),
                            onDelete: () => _deleteProduct(context, product),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _disabledState(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.inventory_2_outlined,
                  size: 48,
                  color: AppColors.emerald,
                ),
                const SizedBox(height: 16),
                Text(
                  'Manajemen stok belum aktif',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Aktifkan fitur ini pada Profil usaha untuk mulai mengelola produk dan persediaan.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.push('/business-profile'),
                  child: const Text('Atur profil usaha'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  void _openEditor(
    BuildContext context, {
    BusinessProduct? product,
    List<BusinessProduct>? availableProducts,
  }) {
    final materials =
        availableProducts ??
        ref.read(financeRepositoryProvider).value?.products ??
        const <BusinessProduct>[];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          _ProductEditor(product: product, availableProducts: materials),
    );
  }

  Future<void> _deleteProduct(
    BuildContext context,
    BusinessProduct product,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus produk?'),
        content: Text(
          'Produk "${product.name}" hanya dapat dihapus saat stoknya habis dan tidak digunakan sebagai bahan resep.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(financeRepositoryProvider.notifier)
          .deleteProduct(product.id);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(financeErrorMessage(error))));
      }
    }
  }
}

class _InventorySummary extends StatelessWidget {
  const _InventorySummary({
    required this.productCount,
    required this.value,
    required this.lowStockCount,
    required this.outOfStockCount,
  });

  final int productCount;
  final double value;
  final int lowStockCount;
  final int outOfStockCount;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ringkasan persediaan',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 22,
            runSpacing: 12,
            children: [
              _SummaryValue(label: 'Produk', value: '$productCount'),
              _SummaryValue(label: 'Nilai stok', value: _currency(value)),
              _SummaryValue(
                label: 'Menipis',
                value: '$lowStockCount',
                color: AppColors.warning,
              ),
              _SummaryValue(
                label: 'Habis',
                value: '$outOfStockCount',
                color: AppColors.error,
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _SummaryValue extends StatelessWidget {
  const _SummaryValue({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
      ),
      Text(
        value,
        style: TextStyle(
          color: color ?? AppColors.textPrimary,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.onEdit,
    required this.onDelete,
  });

  final BusinessProduct product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final statusColor = product.isOutOfStock
        ? AppColors.error
        : product.isLowStock
        ? AppColors.warning
        : AppColors.emerald;
    final status = product.isOutOfStock
        ? 'Stok habis'
        : product.isLowStock
        ? 'Stok menipis'
        : 'Stok aman';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: statusColor.withValues(alpha: 0.1),
                  child: Icon(
                    product.isRawMaterial
                        ? Icons.grass_outlined
                        : Icons.inventory_2_outlined,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        product.sku.isEmpty
                            ? product.category
                            : '${product.category} · ${product.sku}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) =>
                      value == 'edit' ? onEdit() : onDelete(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Ubah')),
                    PopupMenuItem(value: 'delete', child: Text('Hapus')),
                  ],
                ),
              ],
            ),
            const Divider(height: 22),
            Wrap(
              spacing: 22,
              runSpacing: 10,
              children: [
                _SummaryValue(
                  label: 'Stok',
                  value: '${_quantity(product.stock)} ${product.unit}',
                ),
                _SummaryValue(
                  label: 'Harga jual',
                  value: _currency(product.sellingPrice),
                ),
                _SummaryValue(
                  label: 'Nilai persediaan',
                  value: _currency(product.inventoryValue),
                ),
                _SummaryValue(
                  label: 'Status',
                  value: status,
                  color: statusColor,
                ),
              ],
            ),
            if (product.recipe.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Resep produksi: ${product.recipe.length} bahan',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProductEditor extends ConsumerStatefulWidget {
  const _ProductEditor({this.product, required this.availableProducts});

  final BusinessProduct? product;
  final List<BusinessProduct> availableProducts;

  @override
  ConsumerState<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends ConsumerState<_ProductEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _categoryController;
  late final TextEditingController _skuController;
  late final TextEditingController _purchaseController;
  late final TextEditingController _sellingController;
  late final TextEditingController _stockController;
  late final TextEditingController _minimumController;
  late String _unit;
  late bool _isRawMaterial;
  late List<_RecipeInput> _recipe;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _nameController = TextEditingController(text: product?.name ?? '');
    _categoryController = TextEditingController(text: product?.category ?? '');
    _skuController = TextEditingController(text: product?.sku ?? '');
    _purchaseController = TextEditingController(
      text: product?.purchasePrice.toString() ?? '',
    );
    _sellingController = TextEditingController(
      text: product?.sellingPrice.toString() ?? '',
    );
    _stockController = TextEditingController(text: product == null ? '0' : '');
    _minimumController = TextEditingController(
      text: product?.minimumStock.toString() ?? '0',
    );
    final units =
        ref
            .read(currentProfileProvider)
            .value
            ?.businessProfile
            .template
            .units ??
        const ['pcs'];
    _unit = product?.unit ?? units.first;
    _isRawMaterial = product?.isRawMaterial ?? false;
    _recipe =
        product?.recipe
            .map(
              (item) => _RecipeInput(
                productId: item.productId,
                quantity: item.quantity,
              ),
            )
            .toList() ??
        [];
  }

  @override
  void dispose() {
    _nameController.dispose();
    _categoryController.dispose();
    _skuController.dispose();
    _purchaseController.dispose();
    _sellingController.dispose();
    _stockController.dispose();
    _minimumController.dispose();
    for (final item in _recipe) {
      item.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).value?.businessProfile;
    final units = {
      ...?profile?.template.units,
      if (widget.product != null) widget.product!.unit,
    }.toList();
    final materials = widget.availableProducts
        .where((item) => item.isRawMaterial && item.id != widget.product?.id)
        .toList();

    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.product == null ? 'Tambah produk' : 'Ubah produk',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nama produk'),
                validator: _required,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _categoryController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Kategori produk'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _skuController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'SKU / kode produk (opsional)',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _unit,
                decoration: const InputDecoration(labelText: 'Satuan'),
                items: units
                    .map(
                      (unit) =>
                          DropdownMenuItem(value: unit, child: Text(unit)),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _unit = value);
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _purchaseController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Harga beli / biaya satuan',
                        prefixText: 'Rp ',
                      ),
                      validator: _validPrice,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _sellingController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Harga jual',
                        prefixText: 'Rp ',
                      ),
                      validator: _validPrice,
                    ),
                  ),
                ],
              ),
              if (widget.product == null) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: _stockController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: 'Stok awal ($_unit)'),
                  validator: _validNonNegative,
                ),
              ] else ...[
                const SizedBox(height: 8),
                Text(
                  'Stok saat ini: ${_quantity(widget.product!.stock)} ${widget.product!.unit}. Gunakan aktivitas usaha untuk mengubah stok.',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
              const SizedBox(height: 10),
              TextFormField(
                controller: _minimumController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Batas stok menipis ($_unit)',
                ),
                validator: _validNonNegative,
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _isRawMaterial,
                title: const Text('Produk ini bahan baku'),
                onChanged: (value) => setState(() {
                  _isRawMaterial = value;
                  if (value) {
                    for (final item in _recipe) {
                      item.dispose();
                    }
                    _recipe.clear();
                  }
                }),
              ),
              if (!_isRawMaterial) ...[
                const Divider(),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Komposisi produksi per 1 unit produk',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tambah bahan',
                      onPressed: materials.isEmpty
                          ? null
                          : () => setState(
                              () => _recipe.add(
                                _RecipeInput(
                                  productId: materials.first.id,
                                  quantity: 1,
                                ),
                              ),
                            ),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                if (_recipe.isEmpty)
                  const Text(
                    'Opsional. Tambahkan bahan baku agar jumlah dan HPP bahan berkurang otomatis saat produksi.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ..._recipe.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  final available = materials
                      .where(
                        (material) =>
                            material.id == item.productId ||
                            !_recipe.any(
                              (other) =>
                                  !identical(other, item) &&
                                  other.productId == material.id,
                            ),
                      )
                      .toList();
                  final selected =
                      available.any((material) => material.id == item.productId)
                      ? item.productId
                      : available.firstOrNull?.id;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('recipe-$index-${item.productId}'),
                            initialValue: selected,
                            decoration: const InputDecoration(
                              labelText: 'Bahan baku',
                            ),
                            items: available
                                .map(
                                  (material) => DropdownMenuItem(
                                    value: material.id,
                                    child: Text(
                                      material.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) {
                              if (value != null) {
                                setState(() => item.productId = value);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: item.quantityController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Jumlah',
                            ),
                            validator: _validPositive,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hapus bahan',
                          onPressed: () => setState(() {
                            _recipe.removeAt(index).dispose();
                          }),
                          icon: const Icon(
                            Icons.remove_circle_outline,
                            color: AppColors.error,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Simpan produk'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Wajib diisi.' : null;

  String? _validPrice(String? value) {
    final amount = double.tryParse(value ?? '');
    return amount != null && amount > 0 && amount.isFinite
        ? null
        : 'Masukkan nilai lebih dari nol.';
  }

  String? _validNonNegative(String? value) {
    final amount = double.tryParse(value ?? '');
    return amount != null && amount >= 0 && amount.isFinite
        ? null
        : 'Masukkan angka nol atau lebih.';
  }

  String? _validPositive(String? value) {
    final amount = double.tryParse(value ?? '');
    return amount != null && amount > 0 && amount.isFinite
        ? null
        : 'Masukkan angka lebih dari nol.';
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    final purchasePrice = double.parse(_purchaseController.text.trim());
    final product = BusinessProduct(
      id: widget.product?.id ?? const Uuid().v4(),
      name: _nameController.text.trim(),
      category: _categoryController.text.trim(),
      sku: _skuController.text.trim(),
      unit: _unit,
      purchasePrice: purchasePrice,
      averageCost: widget.product?.averageCost ?? purchasePrice,
      sellingPrice: double.parse(_sellingController.text.trim()),
      stock:
          widget.product?.stock ?? double.parse(_stockController.text.trim()),
      minimumStock: double.parse(_minimumController.text.trim()),
      isRawMaterial: _isRawMaterial,
      recipe: _recipe
          .map(
            (item) => ProductRecipeComponent(
              productId: item.productId,
              quantity: double.parse(item.quantityController.text.trim()),
            ),
          )
          .toList(),
      createdAt: widget.product?.createdAt,
    );
    setState(() => _isSaving = true);
    try {
      final repository = ref.read(financeRepositoryProvider.notifier);
      if (widget.product == null) {
        await repository.addProduct(product);
      } else {
        await repository.updateProduct(product);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.product == null
                ? 'Produk berhasil ditambahkan.'
                : 'Produk berhasil diperbarui.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(financeErrorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}

class _RecipeInput {
  _RecipeInput({required this.productId, required double quantity})
    : quantityController = TextEditingController(text: quantity.toString());

  String productId;
  final TextEditingController quantityController;

  void dispose() => quantityController.dispose();
}

class StockHistoryScreen extends ConsumerWidget {
  const StockHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final finance = ref.watch(financeRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat stok')),
      body: finance.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Riwayat stok gagal dimuat.')),
        data: (state) => state.stockMovements.isEmpty
            ? const Center(
                child: Text('Belum ada pergerakan stok yang tercatat.'),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: state.stockMovements.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final movement = state.stockMovements[index];
                  final inbound = {
                    'opening',
                    'purchase_in',
                    'sales_return_in',
                    'adjustment_in',
                    'production_output',
                  }.contains(movement.type);
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            (inbound ? AppColors.emerald : AppColors.warning)
                                .withValues(alpha: 0.1),
                        child: Icon(
                          inbound
                              ? Icons.south_west_rounded
                              : Icons.north_east_rounded,
                          color: inbound
                              ? AppColors.emerald
                              : AppColors.warning,
                        ),
                      ),
                      title: Text(movement.productName),
                      subtitle: Text(
                        '${_movementLabel(movement.type)} · ${DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(movement.date)}${movement.note.isEmpty ? '' : '\n${movement.note}'}',
                      ),
                      isThreeLine: movement.note.isNotEmpty,
                      trailing: Text(
                        '${inbound ? '+' : '-'}${_quantity(movement.quantity)}',
                        style: TextStyle(
                          color: inbound ? AppColors.emerald : AppColors.error,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  String _movementLabel(String type) => switch (type) {
    'opening' => 'Stok awal',
    'purchase_in' => 'Pembelian masuk',
    'sale_out' => 'Penjualan keluar',
    'sales_return_in' => 'Retur penjualan masuk',
    'purchase_return_out' => 'Retur pembelian keluar',
    'adjustment_in' => 'Penyesuaian masuk',
    'adjustment_out' => 'Penyesuaian keluar',
    'production_consumption' => 'Bahan produksi digunakan',
    'production_output' => 'Hasil produksi',
    _ => 'Pergerakan stok',
  };
}

String _currency(double value) => NumberFormat.currency(
  symbol: 'Rp ',
  locale: 'id_ID',
  decimalDigits: 0,
).format(value);

String _quantity(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();
