class BusinessCategoryOption {
  const BusinessCategoryOption({
    required this.id,
    required this.label,
    required this.subcategories,
  });

  final String id;
  final String label;
  final List<String> subcategories;
}

const businessCategoryOptions = <BusinessCategoryOption>[
  BusinessCategoryOption(
    id: 'culinary',
    label: 'Kuliner dan Makanan',
    subcategories: [
      'Rumah makan dan restoran',
      'Rumah Makan Padang',
      'Warung makan dan kedai',
      'Usaha rendang',
      'Keripik balado dan oleh-oleh',
      'Bakery dan toko kue',
      'Kedai kopi dan minuman',
      'Catering',
      'Makanan ringan dan jajanan',
    ],
  ),
  BusinessCategoryOption(
    id: 'trade',
    label: 'Perdagangan dan Retail',
    subcategories: [
      'Toko kelontong',
      'Toko sembako',
      'Toko pakaian',
      'Toko elektronik',
      'Toko kosmetik',
      'Toko perlengkapan rumah tangga',
      'Reseller dan online shop',
    ],
  ),
  BusinessCategoryOption(
    id: 'fashion',
    label: 'Fashion dan Konveksi',
    subcategories: [
      'Penjahit pakaian',
      'Konveksi',
      'Bordir dan sulaman',
      'Hijab dan busana muslim',
      'Songket dan tenun',
      'Aksesori fashion',
    ],
  ),
  BusinessCategoryOption(
    id: 'craft',
    label: 'Kerajinan dan Industri',
    subcategories: [
      'Kerajinan tangan',
      'Souvenir dan oleh-oleh',
      'Industri makanan olahan',
      'Produksi kerupuk dan camilan',
      'Produk kerajinan lokal',
    ],
  ),
  BusinessCategoryOption(
    id: 'agriculture',
    label: 'Pertanian, Peternakan, dan Perikanan',
    subcategories: [
      'Pertanian dan perkebunan',
      'Peternakan',
      'Budidaya ikan',
      'Perikanan dan hasil laut',
      'Perdagangan hasil pertanian',
    ],
  ),
  BusinessCategoryOption(
    id: 'services',
    label: 'Jasa',
    subcategories: [
      'Laundry',
      'Bengkel',
      'Salon dan barbershop',
      'Fotografi dan videografi',
      'Percetakan',
      'Jasa desain dan digital',
      'Servis elektronik',
      'Jasa pendidikan dan kursus',
    ],
  ),
  BusinessCategoryOption(
    id: 'other',
    label: 'Lainnya',
    subcategories: ['Lainnya'],
  ),
];

class BusinessTemplate {
  const BusinessTemplate({
    required this.units,
    required this.incomeCategories,
    required this.expenseCategories,
    required this.operationalActivities,
  });

  final List<String> units;
  final List<String> incomeCategories;
  final List<String> expenseCategories;
  final List<String> operationalActivities;
}

enum BusinessOperationType {
  sale,
  purchase,
  serviceIncome,
  expense,
  salesReturn,
  purchaseReturn,
  adjustmentIn,
  adjustmentOut,
  production,
}

extension BusinessOperationTypeLabel on BusinessOperationType {
  String get storageKey => switch (this) {
    BusinessOperationType.sale => 'sale',
    BusinessOperationType.purchase => 'purchase',
    BusinessOperationType.serviceIncome => 'service_income',
    BusinessOperationType.expense => 'expense',
    BusinessOperationType.salesReturn => 'sales_return',
    BusinessOperationType.purchaseReturn => 'purchase_return',
    BusinessOperationType.adjustmentIn => 'adjustment_in',
    BusinessOperationType.adjustmentOut => 'adjustment_out',
    BusinessOperationType.production => 'production',
  };

  String get label => switch (this) {
    BusinessOperationType.sale => 'Penjualan produk',
    BusinessOperationType.purchase => 'Pembelian barang/bahan',
    BusinessOperationType.serviceIncome => 'Pendapatan jasa',
    BusinessOperationType.expense => 'Biaya operasional',
    BusinessOperationType.salesReturn => 'Retur penjualan',
    BusinessOperationType.purchaseReturn => 'Retur pembelian',
    BusinessOperationType.adjustmentIn => 'Penyesuaian stok masuk',
    BusinessOperationType.adjustmentOut => 'Penyesuaian stok keluar',
    BusinessOperationType.production => 'Produksi',
  };

  bool get requiresProduct =>
      this != BusinessOperationType.serviceIncome &&
      this != BusinessOperationType.expense;

  bool get affectsStock => requiresProduct;
}

const businessTemplates = <String, BusinessTemplate>{
  'culinary': BusinessTemplate(
    units: ['gram', 'kilogram', 'liter', 'buah', 'porsi'],
    incomeCategories: ['Penjualan kuliner', 'Pendapatan catering'],
    expenseCategories: [
      'Bahan baku',
      'Biaya produksi',
      'Kemasan',
      'Operasional',
    ],
    operationalActivities: [
      'Penjualan',
      'Pembelian bahan baku',
      'Produksi',
      'Operasional',
    ],
  ),
  'trade': BusinessTemplate(
    units: ['pcs', 'unit', 'dus', 'lusin', 'karton'],
    incomeCategories: ['Penjualan produk', 'Retur pembelian'],
    expenseCategories: [
      'Pembelian persediaan',
      'Retur penjualan',
      'Operasional',
    ],
    operationalActivities: [
      'Penjualan barang',
      'Pembelian barang',
      'Retur',
      'Penyesuaian stok',
    ],
  ),
  'fashion': BusinessTemplate(
    units: ['meter', 'potong', 'pcs'],
    incomeCategories: ['Penjualan produk', 'Pendapatan jahit'],
    expenseCategories: ['Bahan kain', 'Biaya produksi', 'Operasional'],
    operationalActivities: [
      'Penjualan',
      'Pembelian bahan',
      'Produksi',
      'Operasional',
    ],
  ),
  'craft': BusinessTemplate(
    units: ['pcs', 'set', 'paket', 'kilogram'],
    incomeCategories: ['Penjualan produk', 'Pesanan khusus'],
    expenseCategories: ['Bahan baku', 'Biaya produksi', 'Operasional'],
    operationalActivities: [
      'Penjualan',
      'Pembelian bahan',
      'Produksi',
      'Operasional',
    ],
  ),
  'agriculture': BusinessTemplate(
    units: ['kilogram', 'karung', 'liter', 'hektare', 'ekor'],
    incomeCategories: ['Penjualan hasil panen', 'Pendapatan ternak'],
    expenseCategories: ['Bibit', 'Pupuk dan pakan', 'Perawatan', 'Operasional'],
    operationalActivities: [
      'Pembelian bibit/pakan',
      'Perawatan',
      'Panen',
      'Penjualan hasil',
    ],
  ),
  'services': BusinessTemplate(
    units: ['layanan', 'jam', 'hari', 'kilogram', 'liter'],
    incomeCategories: ['Pendapatan layanan', 'Pendapatan jasa'],
    expenseCategories: ['Perlengkapan', 'Biaya operasional', 'Utilitas'],
    operationalActivities: [
      'Pendapatan layanan',
      'Pembelian perlengkapan',
      'Biaya operasional',
    ],
  ),
  'other': BusinessTemplate(
    units: ['pcs', 'unit', 'kilogram', 'liter', 'layanan'],
    incomeCategories: ['Penjualan', 'Pendapatan jasa'],
    expenseCategories: ['Pembelian', 'Operasional'],
    operationalActivities: ['Pemasukan', 'Pembelian', 'Pengeluaran'],
  ),
};

class BusinessProfile {
  const BusinessProfile({
    this.businessName = '',
    this.categoryId = 'other',
    this.subcategory = 'Lainnya',
    this.customCategory = '',
    this.customCategories = const [],
    this.stockEnabled = false,
    this.costingMethod = 'weighted_average',
  });

  final String businessName;
  final String categoryId;
  final String subcategory;
  final String customCategory;
  final List<String> customCategories;
  final bool stockEnabled;
  final String costingMethod;

  String get categoryLabel {
    if (categoryId == 'other' && customCategory.trim().isNotEmpty) {
      return customCategory.trim();
    }
    return businessCategoryOptions
            .where((category) => category.id == categoryId)
            .firstOrNull
            ?.label ??
        'Lainnya';
  }

  BusinessTemplate get template =>
      businessTemplates[categoryId] ?? businessTemplates['other']!;

  Map<String, dynamic> toJson() => {
    'business_name': businessName.trim(),
    'business_category_id': categoryId,
    'business_subcategory': subcategory,
    'business_custom_category': customCategory.trim(),
    'business_custom_categories': customCategories,
    'business_stock_enabled': stockEnabled,
    'business_costing_method': costingMethod,
  };

  factory BusinessProfile.fromJson(Map<String, dynamic> json) =>
      BusinessProfile(
        businessName: json['business_name'] as String? ?? '',
        categoryId: json['business_category_id'] as String? ?? 'other',
        subcategory: json['business_subcategory'] as String? ?? 'Lainnya',
        customCategory: json['business_custom_category'] as String? ?? '',
        customCategories:
            (json['business_custom_categories'] as List<dynamic>? ?? const [])
                .whereType<String>()
                .toList(),
        stockEnabled: json['business_stock_enabled'] as bool? ?? false,
        costingMethod:
            json['business_costing_method'] as String? ?? 'weighted_average',
      );
}

class BusinessProduct {
  const BusinessProduct({
    required this.id,
    required this.name,
    required this.category,
    required this.sku,
    required this.unit,
    required this.purchasePrice,
    required this.sellingPrice,
    required this.stock,
    required this.minimumStock,
    double? averageCost,
    this.isRawMaterial = false,
    this.recipe = const [],
    this.createdAt,
  }) : averageCost = averageCost ?? purchasePrice;

  final String id;
  final String name;
  final String category;
  final String sku;
  final String unit;
  final double purchasePrice;
  final double averageCost;
  final double sellingPrice;
  final double stock;
  final double minimumStock;
  final bool isRawMaterial;
  final List<ProductRecipeComponent> recipe;
  final DateTime? createdAt;

  double get inventoryValue => stock * averageCost;
  bool get isOutOfStock => stock <= 0;
  bool get isLowStock => stock > 0 && stock <= minimumStock;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'sku': sku,
    'unit': unit,
    'purchase_price': purchasePrice,
    'average_cost': averageCost,
    'selling_price': sellingPrice,
    'stock': stock,
    'minimum_stock': minimumStock,
    'is_raw_material': isRawMaterial,
    'recipe': recipe.map((component) => component.toJson()).toList(),
    'created_at': (createdAt ?? DateTime.now()).toIso8601String(),
  };

  factory BusinessProduct.fromJson(Map<String, dynamic> json) =>
      BusinessProduct(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        category: json['category'] as String? ?? '',
        sku: json['sku'] as String? ?? '',
        unit: json['unit'] as String? ?? 'pcs',
        purchasePrice: (json['purchase_price'] as num? ?? 0).toDouble(),
        averageCost:
            (json['average_cost'] as num? ??
                    json['purchase_price'] as num? ??
                    0)
                .toDouble(),
        sellingPrice: (json['selling_price'] as num? ?? 0).toDouble(),
        stock: (json['stock'] as num? ?? 0).toDouble(),
        minimumStock: (json['minimum_stock'] as num? ?? 0).toDouble(),
        isRawMaterial: json['is_raw_material'] as bool? ?? false,
        recipe: (json['recipe'] as List<dynamic>? ?? const [])
            .map(
              (row) => ProductRecipeComponent.fromJson(
                Map<String, dynamic>.from(row as Map),
              ),
            )
            .toList(),
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );
}

class ProductRecipeComponent {
  const ProductRecipeComponent({
    required this.productId,
    required this.quantity,
  });

  final String productId;
  final double quantity;

  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'quantity': quantity,
  };

  factory ProductRecipeComponent.fromJson(Map<String, dynamic> json) =>
      ProductRecipeComponent(
        productId: json['product_id'] as String,
        quantity: (json['quantity'] as num).toDouble(),
      );
}

class StockMovement {
  const StockMovement({
    required this.id,
    required this.productId,
    required this.productName,
    required this.type,
    required this.quantity,
    required this.unitCost,
    required this.date,
    required this.note,
    this.transactionId,
  });

  final String id;
  final String productId;
  final String productName;
  final String type;
  final double quantity;
  final double unitCost;
  final DateTime date;
  final String note;
  final String? transactionId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'product_id': productId,
    'product_name': productName,
    'type': type,
    'quantity': quantity,
    'unit_cost': unitCost,
    'date': date.toIso8601String(),
    'note': note,
    'transaction_id': transactionId,
  };

  factory StockMovement.fromJson(Map<String, dynamic> json) => StockMovement(
    id: json['id'] as String,
    productId: json['product_id'] as String,
    productName: json['product_name'] as String? ?? '',
    type: json['type'] as String,
    quantity: (json['quantity'] as num).toDouble(),
    unitCost: (json['unit_cost'] as num? ?? 0).toDouble(),
    date: DateTime.parse(json['date'] as String),
    note: json['note'] as String? ?? '',
    transactionId: json['transaction_id'] as String?,
  );
}
