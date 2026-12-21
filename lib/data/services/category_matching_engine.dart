import 'dart:math';

import '../models/finance_models.dart';

enum CategoryMatchKind { exact, caseInsensitive, alias, canonical, fuzzy, none }

class CategoryMatchTarget {
  const CategoryMatchTarget({
    required this.id,
    required this.name,
    required this.isExpense,
  });

  final String id;
  final String name;
  final bool isExpense;
}

class CategoryMatchCandidate {
  const CategoryMatchCandidate({
    required this.target,
    required this.kind,
    required this.confidence,
  });

  final CategoryMatchTarget target;
  final CategoryMatchKind kind;
  final double confidence;
}

class CategoryMatchResult {
  const CategoryMatchResult({
    required this.rawValue,
    required this.normalizedValue,
    required this.candidates,
  });

  final String rawValue;
  final String normalizedValue;
  final List<CategoryMatchCandidate> candidates;

  CategoryMatchCandidate? get uniqueCandidate =>
      candidates.length == 1 ? candidates.first : null;

  bool get isAmbiguous => candidates.length > 1;
}

abstract interface class ICategoryMatcher {
  CategoryMatchResult matchCategory(
    String rawName,
    Iterable<CategoryMatchTarget> targets, {
    bool? isExpense,
  });

  List<CategoryMatchCandidate> candidateCategories(
    String rawName,
    Iterable<CategoryMatchTarget> targets, {
    bool? isExpense,
  });
}

class CategoryNormalization {
  static const _stopWords = <String>{
    'biaya',
    'cost',
    'expense',
    'expenses',
    'usaha',
  };

  static const _semanticAliasGroups = <Set<String>>[
    {
      'operasional',
      'biaya operasional',
      'operasional usaha',
      'operating expense',
      'operating expenses',
    },
  ];

  static String normalize(String value) {
    final ascii = value
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäå]'), 'a')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[òóôõö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll(RegExp(r'[ýÿ]'), 'y')
        .replaceAll(RegExp(r'[ñ]'), 'n')
        .replaceAll(RegExp(r'[ç]'), 'c');
    return ascii
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static String canonical(String value) {
    final words = normalize(value).split(' ').where((word) {
      return word.isNotEmpty && !_stopWords.contains(word);
    }).toList();
    if (words.isEmpty) return normalize(value);
    words.sort();
    return words.join(' ');
  }
}

class CategoryMatchingEngine implements ICategoryMatcher {
  CategoryMatchingEngine({
    this.minimumConfidence = 0.72,
    Map<String, List<String>> aliasesByCategoryId =
        const <String, List<String>>{},
  }) : aliasesByCategoryId = Map.unmodifiable(aliasesByCategoryId);

  final double minimumConfidence;
  final Map<String, List<String>> aliasesByCategoryId;

  FinanceCategory? findExistingCategory(
    String rawName,
    Iterable<FinanceCategory> categories, {
    bool? isExpense,
  }) {
    final targets = categories
        .where(
          (category) => isExpense == null || category.isExpense == isExpense,
        )
        .map(
          (category) => CategoryMatchTarget(
            id: category.id,
            name: category.name,
            isExpense: category.isExpense,
          ),
        );
    final result = matchCategory(rawName, targets);
    if (result.candidates.isEmpty) return null;
    final best = result.candidates.first;
    if (best.confidence < minimumConfidence) return null;
    final categoriesWithBestName = categories
        .where((category) => category.id == best.target.id)
        .toList();
    return categoriesWithBestName.isEmpty ? null : categoriesWithBestName.first;
  }

  @override
  CategoryMatchResult matchCategory(
    String rawName,
    Iterable<CategoryMatchTarget> targets, {
    bool? isExpense,
  }) {
    final candidates = candidateCategories(
      rawName,
      targets,
      isExpense: isExpense,
    );
    return CategoryMatchResult(
      rawValue: rawName,
      normalizedValue: CategoryNormalization.normalize(rawName),
      candidates: candidates,
    );
  }

  @override
  List<CategoryMatchCandidate> candidateCategories(
    String rawName,
    Iterable<CategoryMatchTarget> targets, {
    bool? isExpense,
  }) {
    final normalized = CategoryNormalization.normalize(rawName);
    if (normalized.isEmpty) return const [];

    final canonical = CategoryNormalization.canonical(rawName);
    final candidates = <CategoryMatchCandidate>[];

    for (final target in targets) {
      if (isExpense != null && target.isExpense != isExpense) continue;

      final targetNormalized = CategoryNormalization.normalize(target.name);
      if (target.name == rawName) {
        candidates.add(
          CategoryMatchCandidate(
            target: target,
            kind: CategoryMatchKind.exact,
            confidence: 1,
          ),
        );
        continue;
      }
      if (targetNormalized == normalized) {
        candidates.add(
          CategoryMatchCandidate(
            target: target,
            kind: CategoryMatchKind.caseInsensitive,
            confidence: 0.99,
          ),
        );
        continue;
      }

      final targetAliases = aliasesByCategoryId[target.id] ?? const [];
      final aliasMatched = targetAliases.any(
        (alias) => CategoryNormalization.normalize(alias) == normalized,
      );
      final targetNormalizedAliasGroup = CategoryNormalization
          ._semanticAliasGroups
          .any(
            (group) =>
                group.contains(normalized) && group.contains(targetNormalized),
          );
      if (aliasMatched || targetNormalizedAliasGroup) {
        candidates.add(
          CategoryMatchCandidate(
            target: target,
            kind: CategoryMatchKind.alias,
            confidence: 0.97,
          ),
        );
        continue;
      }

      final targetCanonical = CategoryNormalization.canonical(target.name);
      if (canonical.isNotEmpty &&
          targetCanonical.isNotEmpty &&
          canonical == targetCanonical) {
        candidates.add(
          CategoryMatchCandidate(
            target: target,
            kind: CategoryMatchKind.canonical,
            confidence: 0.94,
          ),
        );
        continue;
      }

      final levenshteinScore = _levenshteinSimilarity(
        normalized,
        targetNormalized,
      );
      final tokenScore = _tokenSimilarity(normalized, targetNormalized);
      final containmentScore = _containmentSimilarity(
        normalized,
        targetNormalized,
      );
      final confidence = max(
        levenshteinScore,
        max(tokenScore * 0.95, containmentScore * 0.9),
      );

      if (confidence >= minimumConfidence) {
        candidates.add(
          CategoryMatchCandidate(
            target: target,
            kind: CategoryMatchKind.fuzzy,
            confidence: double.parse(confidence.toStringAsFixed(4)),
          ),
        );
      }
    }

    candidates.sort((a, b) {
      final confidence = b.confidence.compareTo(a.confidence);
      if (confidence != 0) return confidence;
      return a.target.name.compareTo(b.target.name);
    });
    return candidates;
  }

  static double _levenshteinSimilarity(String source, String candidate) {
    if (source.isEmpty || candidate.isEmpty) return 0;
    final distance = _levenshteinDistance(source, candidate);
    final maximum = max(source.length, candidate.length);
    return 1 - (distance / maximum);
  }

  static int _levenshteinDistance(String source, String candidate) {
    if (source == candidate) return 0;
    if (source.isEmpty) return candidate.length;
    if (candidate.isEmpty) return source.length;

    var previous = List<int>.generate(candidate.length + 1, (index) => index);
    for (var i = 1; i <= source.length; i++) {
      final current = List<int>.filled(candidate.length + 1, 0);
      current[0] = i;
      for (var j = 1; j <= candidate.length; j++) {
        final substitutionCost = source[i - 1] == candidate[j - 1] ? 0 : 1;
        current[j] = [
          current[j - 1] + 1,
          previous[j] + 1,
          previous[j - 1] + substitutionCost,
        ].reduce(min);
      }
      previous = current;
    }
    return previous[candidate.length];
  }

  static double _tokenSimilarity(String source, String candidate) {
    final sourceTokens = source.split(' ').toSet();
    final candidateTokens = candidate.split(' ').toSet();
    if (sourceTokens.isEmpty || candidateTokens.isEmpty) return 0;
    final intersection = sourceTokens.intersection(candidateTokens).length;
    final union = sourceTokens.union(candidateTokens).length;
    return union == 0 ? 0 : intersection / union;
  }

  static double _containmentSimilarity(String source, String candidate) {
    if (source.contains(candidate)) {
      return candidate.length / source.length;
    }
    if (candidate.contains(source)) {
      return source.length / candidate.length;
    }
    return 0;
  }
}
