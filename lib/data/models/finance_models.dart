import 'dart:convert';

import 'package:material_ui/material_ui.dart';

class BusinessModel {
  const BusinessModel({
    required this.id,
    required this.ownerId,
    required this.businessName,
    required this.description,
  });

  final String id;
  final String ownerId;
  final String businessName;
  final String description;

  factory BusinessModel.fromJson(Map<String, dynamic> json) {
    return BusinessModel(
      id: json['id'] as String,
      ownerId: json['owner_id'] as String,
      businessName: json['business_name'] as String,
      description: json['description'] as String? ?? '',
    );
  }
}

class CashAccountModel {
  const CashAccountModel({
    required this.id,
    required this.businessId,
    required this.name,
    required this.accountType,
    required this.openingBalance,
    required this.isActive,
  });

  final String id;
  final String businessId;
  final String name;
  final String accountType;
  final double openingBalance;
  final bool isActive;

  factory CashAccountModel.fromJson(Map<String, dynamic> json) {
    return CashAccountModel(
      id: json['id'] as String,
      businessId: json['business_id'] as String,
      name: json['name'] as String,
      accountType: json['account_type'] as String,
      openingBalance: (json['opening_balance'] as num).toDouble(),
      isActive: json['is_active'] as bool? ?? true,
    );
  }
}

enum TransactionType { income, expense }

String transactionTypeLabel(TransactionType type) {
  switch (type) {
    case TransactionType.income:
      return 'Pemasukan';
    case TransactionType.expense:
      return 'Pengeluaran';
  }
}

TransactionType transactionTypeFromString(String value) {
  return value == 'income' ? TransactionType.income : TransactionType.expense;
}

class FinanceCategory {
  const FinanceCategory({
    required this.id,
    required this.name,
    required this.iconName,
    required this.colorValue,
    required this.isExpense,
  });

  final String id;
  final String name;
  final String iconName;
  final int colorValue;
  final bool isExpense;

  IconData get icon => _iconFromName(iconName);
  Color get color => Color(colorValue);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'iconName': iconName,
    'colorValue': colorValue,
    'isExpense': isExpense,
  };

  factory FinanceCategory.fromJson(Map<String, dynamic> json) {
    return FinanceCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      iconName: json['iconName'] as String? ?? 'category',
      colorValue: json['colorValue'] as int? ?? Colors.blue.toARGB32(),
      isExpense: json['isExpense'] as bool? ?? true,
    );
  }
}

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.title,
    required this.categoryId,
    required this.amount,
    required this.date,
    required this.type,
    required this.description,
    this.transactionNumber,
    this.activityType,
    this.quantity,
    this.unit,
    this.unitPrice,
    this.paymentMethod,
    this.productId,
    this.hpp = 0,
    this.isCashTransaction = true,
  });

  final String id;
  final String title;
  final String categoryId;
  final double amount;
  final DateTime date;
  final TransactionType type;
  final String description;
  final String? transactionNumber;
  final String? activityType;
  final double? quantity;
  final String? unit;
  final double? unitPrice;
  final String? paymentMethod;
  final String? productId;
  final double hpp;
  final bool isCashTransaction;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'categoryId': categoryId,
    'amount': amount,
    'date': date.toIso8601String(),
    'type': type.name,
    'description': description,
    'transactionNumber': transactionNumber,
    'activityType': activityType,
    'quantity': quantity,
    'unit': unit,
    'unitPrice': unitPrice,
    'paymentMethod': paymentMethod,
    'productId': productId,
    'hpp': hpp,
    'isCashTransaction': isCashTransaction,
  };

  factory FinanceTransaction.fromJson(Map<String, dynamic> json) {
    return FinanceTransaction(
      id: json['id'] as String,
      title: json['title'] as String,
      categoryId: json['categoryId'] as String,
      amount: (json['amount'] as num).toDouble(),
      date: DateTime.parse(json['date'] as String),
      type: transactionTypeFromString(json['type'] as String),
      description: json['description'] as String? ?? '',
      transactionNumber: json['transactionNumber'] as String?,
      activityType: json['activityType'] as String?,
      quantity: (json['quantity'] as num?)?.toDouble(),
      unit: json['unit'] as String?,
      unitPrice: (json['unitPrice'] as num?)?.toDouble(),
      paymentMethod: json['paymentMethod'] as String?,
      productId: json['productId'] as String?,
      hpp: (json['hpp'] as num? ?? 0).toDouble(),
      isCashTransaction: json['isCashTransaction'] as bool? ?? true,
    );
  }
}

class DebtEntry {
  const DebtEntry({
    required this.id,
    required this.name,
    required this.contact,
    required this.amount,
    required this.dueDate,
    required this.type,
    required this.description,
  });

  final String id;
  final String name;
  final String contact;
  final double amount;
  final DateTime dueDate;
  final DebtType type;
  final String description;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'contact': contact,
    'amount': amount,
    'dueDate': dueDate.toIso8601String(),
    'type': type.name,
    'description': description,
  };

  factory DebtEntry.fromJson(Map<String, dynamic> json) {
    return DebtEntry(
      id: json['id'] as String,
      name: json['name'] as String,
      contact: json['contact'] as String? ?? '',
      amount: (json['amount'] as num).toDouble(),
      dueDate: DateTime.parse(json['dueDate'] as String),
      type: DebtType.values.firstWhere(
        (e) => e.name == (json['type'] as String),
        orElse: () => DebtType.payable,
      ),
      description: json['description'] as String? ?? '',
    );
  }
}

class FinanceBudget {
  const FinanceBudget({
    required this.id,
    required this.amount,
    required this.period,
    required this.startDate,
    required this.endDate,
  });

  final String id;
  final double amount;
  final String period;
  final DateTime startDate;
  final DateTime endDate;

  factory FinanceBudget.fromJson(Map<String, dynamic> json) {
    return FinanceBudget(
      id: json['id'] as String,
      amount: (json['amount'] as num).toDouble(),
      period: json['period'] as String,
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
    );
  }
}

class FinanceNotification {
  const FinanceNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String message;
  final bool isRead;
  final DateTime createdAt;

  factory FinanceNotification.fromJson(Map<String, dynamic> json) {
    return FinanceNotification(
      id: json['id'] as String,
      title: json['title'] as String,
      message: json['message'] as String? ?? '',
      isRead: json['is_read'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class FinanceImportHistory {
  const FinanceImportHistory({
    required this.id,
    required this.fileName,
    required this.fileHash,
    required this.importedAt,
    required this.importedCount,
    required this.skippedCount,
    required this.failedCount,
    required this.status,
    this.rowFingerprints = const [],
  });

  final String id;
  final String fileName;
  final String fileHash;
  final DateTime importedAt;
  final int importedCount;
  final int skippedCount;
  final int failedCount;
  final String status;
  final List<String> rowFingerprints;

  Map<String, dynamic> toJson() => {
    'id': id,
    'file_name': fileName,
    'file_hash': fileHash,
    'imported_at': importedAt.toIso8601String(),
    'imported_count': importedCount,
    'skipped_count': skippedCount,
    'failed_count': failedCount,
    'status': status,
    'row_fingerprints': rowFingerprints,
  };

  factory FinanceImportHistory.fromJson(Map<String, dynamic> json) =>
      FinanceImportHistory(
        id: json['id'] as String,
        fileName: json['file_name'] as String? ?? '',
        fileHash: json['file_hash'] as String? ?? '',
        importedAt: DateTime.parse(json['imported_at'] as String),
        importedCount: (json['imported_count'] as num? ?? 0).toInt(),
        skippedCount: (json['skipped_count'] as num? ?? 0).toInt(),
        failedCount: (json['failed_count'] as num? ?? 0).toInt(),
        status: json['status'] as String? ?? 'unknown',
        rowFingerprints: (json['row_fingerprints'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList(),
      );
}

class SavingsTarget {
  const SavingsTarget({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.currentAmount,
    this.targetDate,
  });

  final String id;
  final String name;
  final double targetAmount;
  final double currentAmount;
  final DateTime? targetDate;

  factory SavingsTarget.fromJson(Map<String, dynamic> json) {
    return SavingsTarget(
      id: json['id'] as String,
      name: json['target_name'] as String,
      targetAmount: (json['target_amount'] as num).toDouble(),
      currentAmount: (json['current_amount'] as num).toDouble(),
      targetDate: json['target_date'] == null
          ? null
          : DateTime.parse(json['target_date'] as String),
    );
  }
}

enum DebtType { payable, receivable }

String debtTypeLabel(DebtType type) {
  switch (type) {
    case DebtType.payable:
      return 'Hutang';
    case DebtType.receivable:
      return 'Piutang';
  }
}

IconData _iconFromName(String iconName) {
  switch (iconName) {
    case 'shopping_cart':
      return Icons.shopping_cart_outlined;
    case 'restaurant':
      return Icons.restaurant_outlined;
    case 'home':
      return Icons.home_outlined;
    case 'directions_car':
      return Icons.directions_car_outlined;
    case 'trending_up':
      return Icons.trending_up_outlined;
    case 'savings':
      return Icons.savings_outlined;
    case 'favorite':
      return Icons.favorite_outline;
    case 'credit_card':
      return Icons.credit_card_outlined;
    case 'local_hospital':
      return Icons.local_hospital_outlined;
    default:
      return Icons.category_outlined;
  }
}

String encodeJson(Map<String, dynamic> value) => jsonEncode(value);
