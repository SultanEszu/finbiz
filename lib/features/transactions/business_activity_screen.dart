import 'package:finbiz/core/providers/api_providers.dart';
import 'package:finbiz/core/theme/app_colors.dart';
import 'package:finbiz/data/models/business_models.dart';
import 'package:finbiz/data/models/finance_models.dart';
import 'package:finbiz/data/repositories/finance_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class BusinessActivityScreen extends ConsumerStatefulWidget {
  const BusinessActivityScreen({super.key});

  @override
  ConsumerState<BusinessActivityScreen> createState() =>
      _BusinessActivityScreenState();
}

class _BusinessActivityScreenState
    extends ConsumerState<BusinessActivityScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController(text: '1');
  final _priceController = TextEditingController();
  final _noteController = TextEditingController();
  BusinessOperationType _type = BusinessOperationType.serviceIncome;
  String? _productId;
  String? _categoryId;
  String _paymentMethod = 'Tunai';
  DateTime _date = DateTime.now();
  bool _restockReturn = true;
  bool _isSaving = false;

  @override
  void dispose() {
    _quantityController.dispose();
    _priceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finance = ref.watch(financeRepositoryProvider);
    final profile = ref.watch(currentProfileProvider).value?.businessProfile;
    final isInventoryOperation = _type.affectsStock;
    final types = profile?.stockEnabled == true
        ? BusinessOperationType.values
        : BusinessOperationType.values
              .where((type) => !type.affectsStock)
              .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Catat aktivitas usaha')),
      body: finance.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => const Center(
          child: Text('Data keuangan gagal dimuat. Coba buka kembali halaman.'),
        ),
        data: (state) {
          final availableProducts = state.products.where((product) {
            if (_type == BusinessOperationType.production) {
              return !product.isRawMaterial && product.recipe.isNotEmpty;
            }
            if (_type == BusinessOperationType.sale ||
                _type == BusinessOperationType.salesReturn) {
              return !product.isRawMaterial;
            }
            return true;
          }).toList();
          final selectedProduct = availableProducts
              .where((product) => product.id == _productId)
              .firstOrNull;
          final categoryType = _categoryType;
          final availableCategories = categoryType == null
              ? <FinanceCategory>[]
              : state.categories
                    .where(
                      (category) =>
                          category.isExpense ==
                          (categoryType == TransactionType.expense),
                    )
                    .toList();
          final selectedCategoryExists = availableCategories.any(
            (category) => category.id == _categoryId,
          );
          final selectedCategory = selectedCategoryExists
              ? _categoryId
              : availableCategories.firstOrNull?.id;

          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Aktivitas ${profile?.categoryLabel ?? 'usaha'}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Pembelian menambah persediaan, bukan biaya operasional. HPP produk dihitung dengan rata-rata tertimbang bergerak.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<BusinessOperationType>(
                  initialValue: _type,
                  decoration: const InputDecoration(
                    labelText: 'Jenis aktivitas',
                    prefixIcon: Icon(Icons.swap_horiz_rounded),
                  ),
                  items: types
                      .map(
                        (type) => DropdownMenuItem(
                          value: type,
                          child: Text(type.label),
                        ),
                      )
                      .toList(),
                  onChanged: _isSaving ? null : _changeType,
                ),
                if (_type.requiresProduct) ...[
                  const SizedBox(height: 12),
                  if (availableProducts.isEmpty)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.info_outline),
                        title: Text(
                          _type == BusinessOperationType.production
                              ? 'Belum ada produk dengan resep produksi'
                              : 'Belum ada produk untuk aktivitas ini',
                        ),
                        subtitle: const Text(
                          'Tambahkan produk dan bahan baku terlebih dahulu.',
                        ),
                      ),
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue:
                          availableProducts.any(
                            (product) => product.id == _productId,
                          )
                          ? _productId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Produk / bahan',
                        prefixIcon: Icon(Icons.inventory_2_outlined),
                      ),
                      items: availableProducts
                          .map(
                            (product) => DropdownMenuItem(
                              value: product.id,
                              child: Text(
                                '${product.name} · Stok ${_quantity(product.stock)} ${product.unit}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _isSaving
                          ? null
                          : (value) => _selectProduct(value, availableProducts),
                      validator: (value) =>
                          value == null ? 'Pilih produk.' : null,
                    ),
                ],
                if (_type.requiresProduct) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _quantityController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: _type == BusinessOperationType.production
                          ? 'Jumlah hasil produksi'
                          : 'Jumlah (${selectedProduct?.unit ?? 'unit'})',
                    ),
                    validator: _positiveNumber,
                  ),
                ],
                if (_type == BusinessOperationType.sale ||
                    _type == BusinessOperationType.purchase ||
                    _type == BusinessOperationType.salesReturn ||
                    _type == BusinessOperationType.purchaseReturn ||
                    _type == BusinessOperationType.serviceIncome ||
                    _type == BusinessOperationType.expense) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _priceController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText:
                          _type == BusinessOperationType.serviceIncome ||
                              _type == BusinessOperationType.expense
                          ? 'Jumlah transaksi'
                          : 'Harga per satuan',
                      prefixText: 'Rp ',
                    ),
                    validator: _positiveNumber,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    decoration: const InputDecoration(
                      labelText: 'Kategori transaksi',
                      prefixIcon: Icon(Icons.category_outlined),
                    ),
                    items: availableCategories
                        .map(
                          (category) => DropdownMenuItem(
                            value: category.id,
                            child: Text(category.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => _categoryId = value),
                    validator: (value) =>
                        value == null ? 'Pilih kategori transaksi.' : null,
                  ),
                  if (availableCategories.isEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Tambahkan kategori pada menu Kategori atau simpan template Profil usaha.',
                      style: TextStyle(color: AppColors.warning, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _paymentMethod,
                    decoration: const InputDecoration(
                      labelText: 'Metode pembayaran',
                      prefixIcon: Icon(Icons.payments_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Tunai', child: Text('Tunai')),
                      DropdownMenuItem(
                        value: 'Transfer bank',
                        child: Text('Transfer bank'),
                      ),
                      DropdownMenuItem(value: 'QRIS', child: Text('QRIS')),
                      DropdownMenuItem(value: 'Kartu', child: Text('Kartu')),
                      DropdownMenuItem(
                        value: 'Lainnya',
                        child: Text('Lainnya'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _paymentMethod = value);
                      }
                    },
                  ),
                ],
                if (_type == BusinessOperationType.salesReturn) ...[
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _restockReturn,
                    onChanged: (value) =>
                        setState(() => _restockReturn = value),
                    title: const Text('Barang layak dijual kembali'),
                    subtitle: const Text(
                      'Stok ditambahkan kembali dan HPP dikoreksi.',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (selected != null) setState(() => _date = selected);
                  },
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(
                    'Tanggal: ${DateFormat('dd MMM yyyy', 'id_ID').format(_date)}',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _noteController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed:
                      _isSaving ||
                          (isInventoryOperation && availableProducts.isEmpty)
                      ? null
                      : () => _save(
                          selectedProduct: selectedProduct,
                          categoryId: selectedCategory,
                        ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Simpan aktivitas'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  TransactionType? get _categoryType => switch (_type) {
    BusinessOperationType.sale ||
    BusinessOperationType.serviceIncome ||
    BusinessOperationType.purchaseReturn => TransactionType.income,
    BusinessOperationType.purchase ||
    BusinessOperationType.expense ||
    BusinessOperationType.salesReturn => TransactionType.expense,
    _ => null,
  };

  void _changeType(BusinessOperationType? type) {
    if (type == null) return;
    setState(() {
      _type = type;
      _productId = null;
      _categoryId = null;
      _priceController.clear();
      _restockReturn = true;
    });
  }

  void _selectProduct(String? id, List<BusinessProduct> products) {
    if (id == null) return;
    final product = products.firstWhere((item) => item.id == id);
    setState(() {
      _productId = id;
      final price = switch (_type) {
        BusinessOperationType.sale => product.sellingPrice,
        BusinessOperationType.purchase ||
        BusinessOperationType.purchaseReturn => product.purchasePrice,
        BusinessOperationType.salesReturn => product.sellingPrice,
        _ => 0,
      };
      if (price > 0) _priceController.text = price.toString();
    });
  }

  String? _positiveNumber(String? value) {
    final number = double.tryParse(value ?? '');
    return number != null && number > 0 && number.isFinite
        ? null
        : 'Masukkan angka lebih dari nol.';
  }

  Future<void> _save({
    required BusinessProduct? selectedProduct,
    required String? categoryId,
  }) async {
    if (!_formKey.currentState!.validate() || _isSaving) return;
    final amount = double.tryParse(_priceController.text.trim()) ?? 0;
    final quantity = _type.requiresProduct
        ? double.parse(_quantityController.text.trim())
        : 1.0;
    setState(() => _isSaving = true);
    try {
      await ref
          .read(financeRepositoryProvider.notifier)
          .recordBusinessOperation(
            type: _type,
            categoryId: categoryId ?? '',
            productId: selectedProduct?.id,
            quantity: quantity,
            unitPrice: amount,
            unit: selectedProduct?.unit ?? 'layanan',
            paymentMethod: _paymentMethod,
            note: _noteController.text.trim(),
            restockReturn: _restockReturn,
            date: _date,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_type.label} berhasil dicatat.')),
      );
      Navigator.of(context).pop();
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

String _quantity(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();
