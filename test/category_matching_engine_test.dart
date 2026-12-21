import 'package:flutter_test/flutter_test.dart';
import 'package:finbiz/data/services/category_matching_engine.dart';

void main() {
  const targets = [
    CategoryMatchTarget(
      id: 'operational',
      name: 'Operasional',
      isExpense: true,
    ),
    CategoryMatchTarget(id: 'salary', name: 'Gaji', isExpense: true),
  ];

  group('CategoryMatchingEngine', () {
    test('normalizes punctuation, whitespace, and case', () {
      expect(
        CategoryNormalization.normalize('  Operasional--Usaha  '),
        'operasional usaha',
      );
    });

    test('matches exact category', () {
      final result = CategoryMatchingEngine().matchCategory(
        'Operasional',
        targets,
      );

      expect(result.candidates.first.kind, CategoryMatchKind.exact);
      expect(result.candidates.first.confidence, 1);
    });

    test('matches case-insensitive category', () {
      final result = CategoryMatchingEngine().matchCategory(
        'operasional',
        targets,
      );

      expect(
        result.candidates.first.kind,
        isIn([
          CategoryMatchKind.exact,
          CategoryMatchKind.caseInsensitive,
          CategoryMatchKind.alias,
          CategoryMatchKind.canonical,
        ]),
      );
      expect(result.candidates.first.confidence, greaterThanOrEqualTo(0.99));
    });

    test('matches operational aliases and canonical variants', () {
      for (final input in [
        'Biaya Operasional',
        'Operasional Usaha',
        'operating expense',
      ]) {
        final result = CategoryMatchingEngine().matchCategory(input, targets);

        expect(
          result.candidates,
          isNotEmpty,
          reason: '$input should match an existing category',
        );
        expect(
          result.candidates.first.target.id,
          'operational',
          reason: '$input should resolve to Operasional',
        );
        expect(result.candidates.first.confidence, greaterThanOrEqualTo(0.94));
      }
    });

    test('uses configured alias mapping', () {
      final engine = CategoryMatchingEngine(
        aliasesByCategoryId: const {
          'operational': ['Biaya Harian', 'Cost of Operations'],
        },
      );

      final result = engine.matchCategory('cost of operations', targets);

      expect(result.candidates.first.kind, CategoryMatchKind.alias);
      expect(result.candidates.first.confidence, 0.97);
    });

    test('returns fuzzy match with confidence below exact match', () {
      final result = CategoryMatchingEngine().matchCategory(
        'Operasionalis',
        targets,
      );

      expect(result.candidates, isNotEmpty);
      expect(result.candidates.first.kind, CategoryMatchKind.fuzzy);
      expect(result.candidates.first.confidence, greaterThanOrEqualTo(0.72));
      expect(result.candidates.first.confidence, lessThan(1));
    });

    test('filters candidates by category type', () {
      final result = CategoryMatchingEngine().matchCategory(
        'Gaji',
        targets,
        isExpense: false,
      );

      expect(result.candidates, isEmpty);
    });

    test('returns no candidate for an unrelated short name', () {
      final result = CategoryMatchingEngine().matchCategory('XYZ', targets);

      expect(result.candidates, isEmpty);
    });
  });
}
