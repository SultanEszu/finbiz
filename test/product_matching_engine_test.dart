import 'package:flutter_test/flutter_test.dart';
import 'package:finbiz/data/services/product_matching_engine.dart';

void main() {
  const targets = [
    ProductMatchTarget(
      id: 'ayam-potong',
      name: 'Ayam Potong',
      sku: 'AYM-001',
      unit: 'kilogram',
      isRawMaterial: true,
    ),
    ProductMatchTarget(
      id: 'ayam-segar',
      name: 'Ayam Segar',
      sku: 'AYM-002',
      unit: 'kilogram',
      isRawMaterial: true,
    ),
  ];

  group('ProductMatchingService', () {
    test('matches exact name', () {
      final result = ProductMatchingService().matchProduct(
        rawName: 'Ayam Potong',
        rawSku: '',
        targets: targets,
      );

      expect(result.candidates.first.kind, ProductMatchKind.exactName);
      expect(result.candidates.first.confidence, 1);
      expect(result.hasConflict, isFalse);
    });

    test('matches case-insensitive name', () {
      final result = ProductMatchingService().matchProduct(
        rawName: 'AYAM POTONG',
        rawSku: '',
        targets: targets,
      );

      expect(
        result.candidates.first.kind,
        ProductMatchKind.caseInsensitiveName,
      );
      expect(result.candidates.first.confidence, 0.99);
    });

    test('matches exact SKU before name', () {
      final result = ProductMatchingService().matchProduct(
        rawName: 'Nama Baru',
        rawSku: 'aym-001',
        targets: targets,
      );

      expect(result.candidates.first.kind, ProductMatchKind.exactSku);
      expect(result.candidates.first.target.id, 'ayam-potong');
      expect(
        result.conflicts.any(
          (conflict) =>
              conflict.kind ==
              ProductMatchConflictKind.nameOwnedByAnotherProduct,
        ),
        isTrue,
      );
    });

    test('recommends Ayam Potong and Ayam Segar variants as same core', () {
      for (final name in ['Ayam Potong', 'Ayam Segar', 'Daging Ayam']) {
        final result = ProductMatchingService().matchProduct(
          rawName: name,
          rawSku: '',
          targets: targets,
        );

        expect(result.candidates, isNotEmpty);
        expect(
          result.candidates.first.confidence,
          greaterThanOrEqualTo(0.68),
          reason: '$name should have a product recommendation',
        );
      }
    });

    test('uses approved alias', () {
      final aliases = ProductAliasService(
        aliasesByProductId: const {
          'ayam-potong': ['Ayam Broiler', 'Ayam Karkas'],
        },
      );
      final result = ProductMatchingService(aliasService: aliases)
          .matchProduct(rawName: 'ayam karkas', rawSku: '', targets: targets);

      expect(result.candidates.first.kind, ProductMatchKind.alias);
      expect(result.candidates.first.target.id, 'ayam-potong');
      expect(result.candidates.first.confidence, 0.97);
    });

    test('detects raw material conflict', () {
      final result = ProductMatchingService().matchProduct(
        rawName: 'Ayam Potong',
        rawSku: '',
        targets: targets,
        isRawMaterial: false,
      );

      expect(
        result.conflicts.any(
          (conflict) =>
              conflict.kind == ProductMatchConflictKind.rawMaterialMismatch,
        ),
        isTrue,
      );
    });

    test('detects unit conflict', () {
      final result = ProductMatchingService().matchProduct(
        rawName: 'Ayam Potong',
        rawSku: '',
        targets: targets,
        unit: 'pcs',
      );

      expect(
        result.conflicts.any(
          (conflict) => conflict.kind == ProductMatchConflictKind.unitMismatch,
        ),
        isTrue,
      );
    });

    test('normalizes punctuation and whitespace', () {
      expect(ProductNormalization.normalize('  Ayam--Potong  '), 'ayam potong');
      expect(ProductNormalization.normalizeSku(' AYM 001 '), 'aym-001');
    });

    test('detects ambiguous candidates', () {
      const narrowTargets = [
        ProductMatchTarget(
          id: 'ayam',
          name: 'Ayam',
          sku: 'A',
          unit: 'kilogram',
          isRawMaterial: true,
        ),
        ProductMatchTarget(
          id: 'daging-ayam',
          name: 'Daging Ayam',
          sku: 'B',
          unit: 'kilogram',
          isRawMaterial: true,
        ),
      ];

      final result = ProductMatchingService().matchProduct(
        rawName: 'Ayam Segar',
        rawSku: '',
        targets: narrowTargets,
      );

      expect(result.candidates.length, greaterThan(1));
      expect(result.isAmbiguous, isTrue);
      expect(
        result.conflicts.any(
          (conflict) =>
              conflict.kind == ProductMatchConflictKind.ambiguousCandidates,
        ),
        isTrue,
      );
    });
  });

  group('ProductAliasService', () {
    test('adds alias only once', () {
      final aliases = ProductAliasService();

      aliases.addAlias('ayam-potong', ' Ayam  Potong ');
      aliases.addAlias('ayam-potong', 'ayam potong');

      expect(aliases.aliasesFor('ayam-potong').length, 1);
      expect(aliases.matches('Ayam Potong', 'ayam-potong'), isTrue);
    });

    test('ignores empty alias', () {
      final aliases = ProductAliasService();

      aliases.addAlias('ayam-potong', ' ');

      expect(aliases.aliasesFor('ayam-potong'), isEmpty);
    });
  });
}
