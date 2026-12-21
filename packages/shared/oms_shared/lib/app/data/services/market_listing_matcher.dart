import '../models/response/market_model.dart';

/// Matches one exchange's listing to the same listing on another exchange.
/// Order book IDs and ticker symbols can differ between exchanges, so the
/// stable identity is the ISIN code together with the board and a compatible
/// market group (so a PUBLIC listing never resolves to a dead BLOCK/BUYIN book).
class MarketListingMatcher {
  const MarketListingMatcher._();

  static String _normalize(String? value) =>
      (value ?? '').trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static bool _groupsCompatible(String sourceGroup, String candidateGroup) {
    if (sourceGroup.isEmpty || candidateGroup.isEmpty) return true;
    if (sourceGroup == candidateGroup) return true;
    // A spot listing on one exchange may trade on the regular PUBLIC board on
    // the other, whereas BLOCK / BUYIN / ODD / DEBT must never cross-match.
    return (sourceGroup == 'SPUBLIC' && candidateGroup == 'PUBLIC') ||
        (sourceGroup == 'PUBLIC' && candidateGroup == 'SPUBLIC');
  }

  static bool isSameListing(MarketModel source, MarketModel candidate) {
    final sourceIsin = _normalize(source.isinCode);
    final sourceBoard = _normalize(source.board);
    final candidateIsin = _normalize(candidate.isinCode);
    final candidateBoard = _normalize(candidate.board);

    if (sourceIsin.isEmpty ||
        sourceBoard.isEmpty ||
        candidateIsin.isEmpty ||
        candidateBoard.isEmpty ||
        sourceIsin != candidateIsin ||
        sourceBoard != candidateBoard) {
      return false;
    }

    return _groupsCompatible(
      _normalize(source.group),
      _normalize(candidate.group),
    );
  }

  static MarketModel? findSameListing(
    MarketModel source,
    Iterable<MarketModel> candidates,
  ) {
    final sourceGroup = _normalize(source.group);
    MarketModel? publicFallback;
    MarketModel? firstMatch;

    for (final candidate in candidates) {
      if (!isSameListing(source, candidate)) continue;
      final candidateGroup = _normalize(candidate.group);
      if (sourceGroup.isNotEmpty && candidateGroup == sourceGroup) {
        return candidate;
      }
      if (publicFallback == null && candidateGroup == 'PUBLIC') {
        publicFallback = candidate;
      }
      firstMatch ??= candidate;
    }

    return publicFallback ?? firstMatch;
  }
}
