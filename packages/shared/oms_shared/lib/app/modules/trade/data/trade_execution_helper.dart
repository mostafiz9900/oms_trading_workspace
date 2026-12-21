import '../../../core/utils/extensions/market_model_extensions.dart';
import '../../../data/models/market_identifier.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/models/response/user_order.dart';

typedef SellPnlPreview = ({double pnlAmount, double pnlPercent});
typedef BuyAvgPreview = ({double currentAvg, double newAvg, double delta});
typedef OpenOrdersSummary = ({
  int totalCount,
  int buyCount,
  int buyQty,
  int sellCount,
  int sellQty,
});

/// Pure, side-effect-free calculation & order-matching helpers for the Trade
/// execution workflow. Never mutates controllers or order submit payloads.
abstract final class TradeExecutionHelper {
  /// Default maximum order quantity fallback (matches `HomeController.maxOrderQty`).
  static const int defaultMaxQty = 999999999;

  /// Resolves the effective unit price used for Buy allocation & previews:
  /// prefers the user's entered price when valid (> 0), falling back to the
  /// instrument's live active price (e.g. for Market orders where price is 0).
  static double effectivePrice({
    required double? enteredPrice,
    required MarketModel market,
  }) {
    if (enteredPrice != null && enteredPrice.isFinite && enteredPrice > 0) {
      return enteredPrice;
    }
    final live = market.activePrice;
    return live > 0 ? live : 0.0;
  }

  /// Computes share quantity for a `%` allocation chip (`0.25`, `0.50`, `0.75`,
  /// `1.0`).
  ///
  /// - **BUY**: `floor((availableCash * fraction) / unitPrice)`
  /// - **SELL**: `floor(saleableQty * fraction)` (exact `saleableQty` at `1.0`)
  static int computeAllocationQty({
    required bool isBuy,
    required double fraction,
    required double availableCash,
    required int saleableQty,
    required double unitPrice,
    int maxQty = defaultMaxQty,
  }) {
    final clampedFraction = fraction.clamp(0.0, 1.0);
    if (clampedFraction <= 0) return 0;

    if (!isBuy) {
      if (saleableQty <= 0) return 0;
      final qty = clampedFraction >= 1.0
          ? saleableQty
          : (saleableQty * clampedFraction).floor();
      return qty.clamp(0, maxQty);
    }

    if (!availableCash.isFinite || availableCash <= 0) return 0;
    if (!unitPrice.isFinite || unitPrice <= 0) return 0;
    final budget = availableCash * clampedFraction;
    final qty = (budget / unitPrice).floor();
    return qty.clamp(0, maxQty);
  }

  /// Supported `%` allocation fractions shown in the Trade order form.
  static const List<double> allocationFractions = <double>[
    0.25,
    0.50,
    0.75,
    1.0,
  ];

  /// Returns the single [allocationFractions] entry that matches [currentQty],
  /// or `null` when [currentQty] is zero or does not match any preset.
  ///
  /// For small capacities (e.g. `saleableQty == 2`, where both 50% and 75%
  /// floor to `1`), picks the fraction closest to `currentQty / maxAllocQty`
  /// so at most one preset chip appears selected.
  static double? matchedAllocationFraction({
    required int currentQty,
    required bool isBuy,
    required double availableCash,
    required int saleableQty,
    required double unitPrice,
    int maxQty = defaultMaxQty,
  }) {
    if (currentQty <= 0) return null;
    final maxAlloc = computeAllocationQty(
      isBuy: isBuy,
      fraction: 1.0,
      availableCash: availableCash,
      saleableQty: saleableQty,
      unitPrice: unitPrice,
      maxQty: maxQty,
    );
    if (maxAlloc <= 0) return null;

    final matches = <double>[];
    for (final fraction in allocationFractions) {
      final presetQty = computeAllocationQty(
        isBuy: isBuy,
        fraction: fraction,
        availableCash: availableCash,
        saleableQty: saleableQty,
        unitPrice: unitPrice,
        maxQty: maxQty,
      );
      if (presetQty > 0 && presetQty == currentQty) {
        matches.add(fraction);
      }
    }
    if (matches.isEmpty) return null;
    if (matches.length == 1) return matches.first;

    final ratio = currentQty / maxAlloc;
    matches.sort((a, b) => (a - ratio).abs().compareTo((b - ratio).abs()));
    return matches.first;
  }

  /// Percentage of [maxAllocQty] currently allocated by [currentQty].
  /// Returns `null` when [maxAllocQty] <= 0 or [currentQty] <= 0.
  static double? allocationUsedPercent({
    required int currentQty,
    required int maxAllocQty,
  }) {
    if (currentQty <= 0 || maxAllocQty <= 0) return null;
    return (currentQty / maxAllocQty) * 100.0;
  }

  /// Estimated realized P&L when selling [sellQty] shares at [sellPrice]
  /// against an existing holding average cost [avgCost].
  static SellPnlPreview? computeSellPnlPreview({
    required double sellPrice,
    required int sellQty,
    required double avgCost,
  }) {
    if (sellPrice <= 0 || sellQty <= 0 || avgCost <= 0) return null;
    if (!sellPrice.isFinite || !avgCost.isFinite) return null;
    final pnlAmount = (sellPrice - avgCost) * sellQty;
    final pnlPercent = ((sellPrice - avgCost) / avgCost) * 100.0;
    return (pnlAmount: pnlAmount, pnlPercent: pnlPercent);
  }

  /// Projected weighted average cost after buying [buyQty] additional shares
  /// at [buyPrice] on top of an existing holding ([currentQty] @ [currentAvg]).
  static BuyAvgPreview? computeBuyAvgPreview({
    required double buyPrice,
    required int buyQty,
    required int currentQty,
    required double currentAvg,
  }) {
    if (buyPrice <= 0 || buyQty <= 0 || currentQty <= 0 || currentAvg <= 0) {
      return null;
    }
    if (!buyPrice.isFinite || !currentAvg.isFinite) return null;
    final totalQty = currentQty + buyQty;
    final newAvg = ((currentQty * currentAvg) + (buyQty * buyPrice)) / totalQty;
    return (currentAvg: currentAvg, newAvg: newAvg, delta: newAvg - currentAvg);
  }

  static const Set<String> _workingOrderStatuses = {
    'NEW',
    'PARTIALLY_FILLED',
    'PARTIALLY FILLED',
    'PENDING',
    'PENDING_NEW',
    'PENDING_REPLACE',
    'REPLACED',
    'ACCEPTED',
    'OPEN',
    'Z',
  };

  /// Returns `true` when [order] is still an active working order on the book.
  ///
  /// Matches the OMS backend's real `status` (`Working`, `Done`, `Terminated`,
  /// `Expired`) and FIX `orderStatus` (`NEW`, `PARTIALLY_FILLED`, `FILLED`,
  /// `CANCELED`, `REJECTED`, `REPLACED`, `Z`) conventions used in
  /// `OrderHistoryWidget`.
  static bool isWorkingOrder(UserOrder order) {
    final s1 = (order.orderStatus ?? '').trim().toUpperCase();
    final s2 = (order.status ?? '').trim().toUpperCase();

    // Terminal OMS `status` always wins (e.g. a replaced parent order can have
    // `orderStatus: 'REPLACED'` alongside `status: 'Terminated'`).
    if (s2.contains('TERMINATED') ||
        s2.contains('DONE') ||
        s2.contains('EXPIRED') ||
        s2.contains('CANCEL') ||
        s2.contains('REJECT') ||
        s2 == 'FILLED') {
      return false;
    }

    // Terminal FIX `orderStatus` (preserve PARTIALLY_FILLED as working).
    if (s1 == 'FILLED' ||
        s1.contains('CANCEL') ||
        s1.contains('REJECT') ||
        s1.contains('EXPIRED') ||
        s1.contains('DONE')) {
      return false;
    }

    final leaves = order.leavesQty;
    final cum = order.cumQty ?? 0;
    if (leaves != null && leaves <= 0 && cum > 0) {
      return false;
    }

    if (s2.contains('WORKING')) {
      return true;
    }
    if (_workingOrderStatuses.contains(s1)) {
      return true;
    }
    return (leaves ?? 0) > 0;
  }

  /// Remaining working quantity for an open order (`leavesQty` -> `remainingQty`
  /// -> `sentQty - cumQty`).
  static int openOrderRemainingQty(UserOrder order) {
    final leaves = order.leavesQty;
    if (leaves != null && leaves > 0) return leaves;
    final rawRem = order.remainingQty;
    final parsedRem = rawRem is int
        ? rawRem
        : int.tryParse(rawRem?.toString().trim() ?? '');
    if (parsedRem != null && parsedRem > 0) return parsedRem;
    final sent = order.sentQty ?? 0;
    final cum = order.cumQty ?? 0;
    final diff = sent - cum;
    return diff > 0 ? diff : (sent > 0 ? sent : 0);
  }

  /// Summarizes open working orders into total count plus BUY/SELL order counts
  /// and remaining share quantities.
  static OpenOrdersSummary summarizeOpenOrders(List<UserOrder> openOrders) {
    var buyCount = 0;
    var buyQty = 0;
    var sellCount = 0;
    var sellQty = 0;
    for (final order in openOrders) {
      final side = (order.side ?? '').trim().toUpperCase();
      final qty = openOrderRemainingQty(order);
      if (side == 'BUY') {
        buyCount++;
        buyQty += qty;
      } else if (side == 'SELL') {
        sellCount++;
        sellQty += qty;
      }
    }
    return (
      totalCount: openOrders.length,
      buyCount: buyCount,
      buyQty: buyQty,
      sellCount: sellCount,
      sellQty: sellQty,
    );
  }

  /// Working open orders in [orders] matching [market] (by normalized
  /// `orderBookId` — including `CSE_<id>` & numeric strings — or symbol/ticker).
  ///
  /// Supply [predicate] (e.g. `home.canActOnOrder(o, scope: ExchangeScope.quoteTrade)`)
  /// on multi-exchange houses so orders from the inactive exchange are excluded.
  static List<UserOrder> openOrdersForInstrument(
    List<UserOrder> orders,
    MarketModel market, {
    bool Function(UserOrder order)? predicate,
  }) {
    if (orders.isEmpty) return const [];
    final targets = <String>{
      for (final raw in [
        market.shortName,
        market.ticker,
        market.filterName,
        market.displayName,
      ])
        if ((raw ?? '').trim().isNotEmpty) raw!.trim().toUpperCase(),
    };
    final targetOrderBook = market.orderBook;
    final targetObInt = targetOrderBook != null
        ? cseOrderBookIdToInt(targetOrderBook)
        : null;
    final targetObStr = targetOrderBook?.toString().trim().toUpperCase();
    if (targets.isEmpty && targetOrderBook == null) return const [];

    final matches = <UserOrder>[];
    final seenIds = <String>{};
    for (final order in orders) {
      if (!isWorkingOrder(order)) continue;
      if (predicate != null && !predicate(order)) continue;

      var matchesOrderBook = false;
      final orderOb = order.orderBookId;
      if (targetOrderBook != null && orderOb != null) {
        if (orderOb == targetOrderBook) {
          matchesOrderBook = true;
        } else {
          final orderObInt = cseOrderBookIdToInt(orderOb);
          if (targetObInt != null &&
              orderObInt != null &&
              orderObInt == targetObInt) {
            matchesOrderBook = true;
          } else if (targetObStr != null &&
              orderOb.toString().trim().toUpperCase() == targetObStr) {
            matchesOrderBook = true;
          }
        }
      }

      final name = (order.name ?? '').trim().toUpperCase();
      final matchesName = name.isNotEmpty && targets.contains(name);
      if (matchesOrderBook || matchesName) {
        final dedupKey = (order.clientOrderId ?? '').trim().isNotEmpty
            ? 'cl:${order.clientOrderId!.trim()}'
            : ((order.orderId ?? '').trim().isNotEmpty
                  ? 'id:${order.orderId!.trim()}'
                  : null);
        if (dedupKey != null && !seenIds.add(dedupKey)) continue;
        matches.add(order);
      }
    }
    return matches;
  }
}
