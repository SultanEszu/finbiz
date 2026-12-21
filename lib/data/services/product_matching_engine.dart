import 'dart:math';

enum ProductMatchKind {
  exactSku,
  exactName,
  caseInsensitiveName,
  alias,
  canonical,
  semantic,
  fuzzy,
  none,
}

enum ProductMatchConflictKind {
  none,
  skuOwnedByAnotherProduct,
  nameOwnedByAnotherProduct,
  rawMaterialMismatch,
  unitMismatch,
  ambiguousCandidates,
}

class ProductMatchTarget {
  const ProductMatchTarget({
    required this.id,
    required this.name,
    required this.sku,
    required this.unit,
    required this.isRawMaterial,
  });

  final String id;
  final String name;
  final String sku;
  final String unit;
  final bool isRawMaterial;
}

class ProductMatchCandidate {
  const ProductMatchCandidate({
    required this.target,
    required this.kind,
    required this.confidence,
  });

  final ProductMatchTarget target;
  final ProductMatchKind kind;
  final double confidence;
}

class ProductMatchConflict {
  const ProductMatchConflict({required this.kind, required this.message});

  final ProductMatchConflictKind kind;
  final String message;
}

class ProductMatchResult {
  const ProductMatchResult({
    required this.rawName,
    required this.rawSku,
    required this.normalizedName,
    required this.normalizedSku,
    required this.candidates,
    this.conflicts = const [],
  });

  final String rawName;
  final String rawSku;
  final String normalizedName;
  final String normalizedSku;
  final List<ProductMatchCandidate> candidates;
  final List<ProductMatchConflict> conflicts;

  ProductMatchCandidate? get bestCandidate =>
      candidates.isEmpty ? null : candidates.first;

  bool get isAmbiguous =>
      candidates.length > 1 &&
      bestCandidate != null &&
      candidates[1].confidence >= bestCandidate!.confidence - 0.03;

  bool get hasConflict => conflicts.any(
    (conflict) => conflict.kind != ProductMatchConflictKind.none,
  );
}

class ProductNormalization {
  static String normalize(String value) {
    final normalized = value
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäå]'), 'a')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[òóôõö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    return normalized;
  }

  static String normalizeSku(String value) =>
      normalize(value).replaceAll(' ', '-');

  static String canonical(String value) {
    final words = normalize(value)
        .split(' ')
        .where((word) => word.isNotEmpty)
        .where(
          (word) =>
              !const {'daging', 'fresh', 'segar', 'potong'}.contains(word),
        )
        .toList();
    if (words.isEmpty) return normalize(value);
    words.sort();
    return words.join(' ');
  }
}

class ProductAliasService {
  ProductAliasService({
    Map<String, List<String>> aliasesByProductId =
        const <String, List<String>>{},
  }) : _aliases = _copyAliases(aliasesByProductId);

  final Map<String, List<String>> _aliases;

  static Map<String, List<String>> _copyAliases(
    Map<String, List<String>> aliases,
  ) => {
    for (final entry in aliases.entries)
      entry.key: List<String>.unmodifiable(entry.value),
  };

  void addAlias(String productId, String alias) {
    if (productId.isEmpty || ProductNormalization.normalize(alias).isEmpty) {
      return;
    }
    final aliases = List<String>.from(_aliases[productId] ?? const []);
    if (!aliases.any(
      (item) =>
          ProductNormalization.normalize(item) ==
          ProductNormalization.normalize(alias),
    )) {
      aliases.add(alias);
      _aliases[productId] = List<String>.unmodifiable(aliases);
    }
  }

  Iterable<String> aliasesFor(String productId) =>
      _aliases[productId] ?? const [];

  bool matches(String source, String productId) {
    final normalizedSource = ProductNormalization.normalize(source);
    return _aliases[productId]?.any(
          (alias) => ProductNormalization.normalize(alias) == normalizedSource,
        ) ??
        false;
  }

  Map<String, List<String>> get aliasesByProductId =>
      Map<String, List<String>>.unmodifiable(_aliases);
}

abstract interface class ProductSimilarityScoring {
  double score({
    required String rawName,
    required String rawSku,
    required ProductMatchTarget target,
  });
}

class DefaultProductSimilarityScoring implements ProductSimilarityScoring {
  const DefaultProductSimilarityScoring({this.minimumConfidence = 0.68});

  final double minimumConfidence;

  @override
  double score({
    required String rawName,
    required String rawSku,
    required ProductMatchTarget target,
  }) {
    final sourceName = ProductNormalization.normalize(rawName);
    final targetName = ProductNormalization.normalize(target.name);
    if (sourceName.isEmpty || targetName.isEmpty) return 0;

    final levenshtein = _levenshteinSimilarity(sourceName, targetName);
    final token = _tokenSimilarity(sourceName, targetName);
    final containment = _containmentSimilarity(sourceName, targetName);

    final sourceWords = sourceName.split(' ').toSet();
    final targetWords = targetName.split(' ').toSet();
    final sharedCoreWords = sourceWords.intersection(targetWords).difference(
      const {'potong', 'segar', 'daging', 'fresh'},
    ).length;
    final semantic =
        sharedCoreWords > 0 && _isChickenVariant(sourceName, targetName)
        ? 0.88
        : 0.0;

    final rawNormalizedSku = ProductNormalization.normalizeSku(rawSku);
    final targetNormalizedSku = ProductNormalization.normalizeSku(target.sku);
    final skuScore =
        rawNormalizedSku.isNotEmpty &&
            targetNormalizedSku.isNotEmpty &&
            rawNormalizedSku == targetNormalizedSku
        ? 1.0
        : 0.0;

    return max(
      skuScore,
      max(semantic, max(levenshtein, max(token * 0.92, containment * 0.86))),
    ).toDouble();
  }

  bool _isChickenVariant(String source, String target) {
    final combined = '$source $target';
    return combined.contains('ayam') &&
        const {
          'daging',
          'potong',
          'segar',
          'fresh',
        }.any((word) => combined.contains(word));
  }

  static double _levenshteinSimilarity(String source, String candidate) {
    if (source == candidate) return 1;
    final distance = _levenshteinDistance(source, candidate);
    final maximum = max(source.length, candidate.length);
    return maximum == 0 ? 0 : 1 - distance / maximum;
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

abstract interface class IProductMatchingService {
  ProductMatchResult matchProduct({
    required String rawName,
    required String rawSku,
    required Iterable<ProductMatchTarget> targets,
    bool? isRawMaterial,
    String? unit,
  });
}

class ProductMatchingService implements IProductMatchingService {
  ProductMatchingService({
    ProductAliasService? aliasService,
    ProductSimilarityScoring? similarityScoring,
    this.minimumConfidence = 0.68,
  }) : aliasService = aliasService ?? ProductAliasService(),
       similarityScoring =
           similarityScoring ?? const DefaultProductSimilarityScoring();

  final ProductAliasService aliasService;
  final ProductSimilarityScoring similarityScoring;
  final double minimumConfidence;

  @override
  ProductMatchResult matchProduct({
    required String rawName,
    required String rawSku,
    required Iterable<ProductMatchTarget> targets,
    bool? isRawMaterial,
    String? unit,
  }) {
    final normalizedName = ProductNormalization.normalize(rawName);
    final normalizedSku = ProductNormalization.normalizeSku(rawSku);
    final candidates = <ProductMatchCandidate>[];
    final conflicts = <ProductMatchConflict>[];

    for (final target in targets) {
      if (normalizedSku.isNotEmpty &&
          ProductNormalization.normalizeSku(target.sku) == normalizedSku) {
        candidates.add(
          ProductMatchCandidate(
            target: target,
            kind: ProductMatchKind.exactSku,
            confidence: 1,
          ),
        );
        continue;
      }

      final targetName = ProductNormalization.normalize(target.name);
      if (target.name == rawName) {
        candidates.add(
          ProductMatchCandidate(
            target: target,
            kind: ProductMatchKind.exactName,
            confidence: 1,
          ),
        );
        continue;
      }
      if (targetName == normalizedName) {
        candidates.add(
          ProductMatchCandidate(
            target: target,
            kind: ProductMatchKind.caseInsensitiveName,
            confidence: 0.99,
          ),
        );
        continue;
      }
      if (aliasService.matches(rawName, target.id)) {
        candidates.add(
          ProductMatchCandidate(
            target: target,
            kind: ProductMatchKind.alias,
            confidence: 0.97,
          ),
        );
        continue;
      }

      final canonicalName = ProductNormalization.canonical(rawName);
      final targetCanonical = ProductNormalization.canonical(target.name);
      if (canonicalName.isNotEmpty && canonicalName == targetCanonical) {
        candidates.add(
          ProductMatchCandidate(
            target: target,
            kind: ProductMatchKind.canonical,
            confidence: 0.94,
          ),
        );
        continue;
      }

      final semantic = _isSemanticChickenMatch(rawName, target.name);
      if (semantic) {
        candidates.add(
          ProductMatchCandidate(
            target: target,
            kind: ProductMatchKind.semantic,
            confidence: 0.88,
          ),
        );
        continue;
      }

      final score = similarityScoring.score(
        rawName: rawName,
        rawSku: rawSku,
        target: target,
      );
      if (score >= minimumConfidence) {
        candidates.add(
          ProductMatchCandidate(
            target: target,
            kind: ProductMatchKind.fuzzy,
            confidence: double.parse(score.toStringAsFixed(4)),
          ),
        );
      }
    }

    candidates.sort((a, b) {
      final confidence = b.confidence.compareTo(a.confidence);
      if (confidence != 0) return confidence;
      return a.target.name.compareTo(b.target.name);
    });

    if (normalizedSku.isNotEmpty) {
      final skuOwners = targets
          .where(
            (target) =>
                ProductNormalization.normalizeSku(target.sku) == normalizedSku,
          )
          .toList();
      if (skuOwners.length > 1) {
        conflicts.add(
          const ProductMatchConflict(
            kind: ProductMatchConflictKind.skuOwnedByAnotherProduct,
            message: 'SKU digunakan oleh lebih dari satu produk.',
          ),
        );
      }
      if (candidates.isNotEmpty &&
          candidates.first.kind == ProductMatchKind.exactSku &&
          normalizedName.isNotEmpty &&
          ProductNormalization.normalize(candidates.first.target.name) !=
              normalizedName) {
        conflicts.add(
          const ProductMatchConflict(
            kind: ProductMatchConflictKind.nameOwnedByAnotherProduct,
            message:
                'SKU cocok, tetapi nama produk berbeda; konfirmasi pemetaan.',
          ),
        );
      }
    }

    if (isRawMaterial != null &&
        candidates.isNotEmpty &&
        candidates.first.target.isRawMaterial != isRawMaterial) {
      conflicts.add(
        const ProductMatchConflict(
          kind: ProductMatchConflictKind.rawMaterialMismatch,
          message: 'Produk cocok tetapi status bahan baku berbeda; konfirmasi pemetaan.',
        ),
      );
    }

    if (unit != null &&
        unit.trim().isNotEmpty &&
        candidates.isNotEmpty &&
        candidates.first.target.unit.trim().isNotEmpty &&
        ProductNormalization.normalize(candidates.first.target.unit) !=
            ProductNormalization.normalize(unit)) {
      conflicts.add(
        const ProductMatchConflict(
          kind: ProductMatchConflictKind.unitMismatch,
          message: 'Produk cocok tetapi satuan berbeda; konfirmasi pemetaan.',
        ),
      );
    }

    if (candidates.length > 1 &&
        candidates[1].confidence >= candidates.first.confidence - 0.03) {
      conflicts.add(
        const ProductMatchConflict(
          kind: ProductMatchConflictKind.ambiguousCandidates,
          message: 'Nama produk menghasilkan beberapa kandidat yang sama kuat.',
        ),
      );
    }

    return ProductMatchResult(
      rawName: rawName,
      rawSku: rawSku,
      normalizedName: normalizedName,
      normalizedSku: normalizedSku,
      candidates: candidates,
      conflicts: conflicts,
    );
  }

  static bool _isSemanticChickenMatch(String source, String target) {
    final combined =
        '${ProductNormalization.normalize(source)} '
        '${ProductNormalization.normalize(target)}';
    return combined.contains('ayam') &&
        const {
          'daging',
          'potong',
          'segar',
          'fresh',
        }.any((word) => combined.contains(word));
  }
}
