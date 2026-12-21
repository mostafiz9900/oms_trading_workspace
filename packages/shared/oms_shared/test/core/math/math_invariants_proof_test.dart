import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/utils/extensions/market_model_extensions.dart';
import 'package:oms_shared/app/core/utils/helpers/formatter_helper.dart';
import 'package:oms_shared/app/core/utils/helpers/zero_price_input_formatter.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/response/market_depth_model.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/data/models/response/user_order.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/cse_market_service.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/orders/views/local_widgets/order_history_widget.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:oms_shared/app/modules/trade/data/trade_execution_helper.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuietHomeController extends HomeController {
  _QuietHomeController(HomeRepository repo) : super(homeRepository: repo) {
    disclosedQtyTextEditField = TextEditingController();
    qtyTextEditField = TextEditingController();
    minQtyTextEditField = TextEditingController();
    tradPriceTextEditField = TextEditingController();
    tradePriceFocusNode = FocusNode();
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  Future<void> onReady() async {}

  @override
  // ignore: must_call_super
  void onClose() {}
}

class _QuietPositionController extends PositionController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  // Deterministic PRNG so every CI run verifies the exact same property space.
  math.Random makeRng([int seed = 20261221]) => math.Random(seed);

  group('Proof 1 — Buying Power & Allocation % Invariants', () {
    test('BUY allocation never exceeds cash budget, is maximal, and respects maxQty (500 trials)', () {
      final rng = makeRng(101);
      for (var i = 0; i < 500; i++) {
        final cash = rng.nextDouble() * 50_000_000; // 0 .. 5 Cr BDT
        final price = (rng.nextInt(50000) + 1) / 10.0; // 0.1 .. 5000.0
        final fraction = rng.nextDouble() * 1.4 - 0.2; // tests clamping [-0.2, 1.2]
        final maxQty = rng.nextBool()
            ? TradeExecutionHelper.defaultMaxQty
            : rng.nextInt(5000) + 1;

        final qty = TradeExecutionHelper.computeAllocationQty(
          isBuy: true,
          fraction: fraction,
          availableCash: cash,
          saleableQty: 0,
          unitPrice: price,
          maxQty: maxQty,
        );

        final clampedF = fraction.clamp(0.0, 1.0);
        final budget = cash * clampedF;

        expect(qty, greaterThanOrEqualTo(0));
        expect(qty, lessThanOrEqualTo(maxQty));
        expect(
          qty * price,
          lessThanOrEqualTo(budget + 1e-6),
          reason: 'trial $i: qty=$qty price=$price budget=$budget',
        );
        if (clampedF > 0 && qty < maxQty) {
          expect(
            (qty + 1) * price,
            greaterThan(budget - 1e-6),
            reason: 'trial $i: maximal share count violated',
          );
        }
      }
    });

    test('BUY and SELL allocations are monotonically non-decreasing across 25%..100% (300 trials)', () {
      final rng = makeRng(102);
      for (var i = 0; i < 300; i++) {
        final cash = rng.nextDouble() * 5_000_000;
        final price = (rng.nextInt(20000) + 1) / 10.0;
        final saleable = rng.nextInt(50000);

        final buyQtys = [
          for (final f in TradeExecutionHelper.allocationFractions)
            TradeExecutionHelper.computeAllocationQty(
              isBuy: true,
              fraction: f,
              availableCash: cash,
              saleableQty: saleable,
              unitPrice: price,
            ),
        ];
        final sellQtys = [
          for (final f in TradeExecutionHelper.allocationFractions)
            TradeExecutionHelper.computeAllocationQty(
              isBuy: false,
              fraction: f,
              availableCash: cash,
              saleableQty: saleable,
              unitPrice: price,
            ),
        ];

        for (var j = 1; j < buyQtys.length; j++) {
          expect(buyQtys[j], greaterThanOrEqualTo(buyQtys[j - 1]));
          expect(sellQtys[j], greaterThanOrEqualTo(sellQtys[j - 1]));
        }
        expect(sellQtys.last, saleable);

        // Matched chip invariant: every non-zero preset maps to a valid chip
        // whose computed quantity equals currentQty.
        for (final q in buyQtys) {
          final matched = TradeExecutionHelper.matchedAllocationFraction(
            currentQty: q,
            isBuy: true,
            availableCash: cash,
            saleableQty: saleable,
            unitPrice: price,
          );
          if (q <= 0) {
            expect(matched, isNull);
          } else {
            expect(matched, isIn(TradeExecutionHelper.allocationFractions));
            final recomputed = TradeExecutionHelper.computeAllocationQty(
              isBuy: true,
              fraction: matched!,
              availableCash: cash,
              saleableQty: saleable,
              unitPrice: price,
            );
            expect(recomputed, q);
          }
        }
      }
    });

    test('adversarial inputs (0, negative, NaN, Infinity) never throw and safely return 0', () {
      const badDoubles = [
        0.0,
        -0.0,
        -100.0,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ];
      for (final bad in badDoubles) {
        expect(
          TradeExecutionHelper.computeAllocationQty(
            isBuy: true,
            fraction: 1.0,
            availableCash: bad,
            saleableQty: 100,
            unitPrice: 50.0,
          ),
          0,
        );
        expect(
          TradeExecutionHelper.computeAllocationQty(
            isBuy: true,
            fraction: 1.0,
            availableCash: 100000.0,
            saleableQty: 100,
            unitPrice: bad,
          ),
          0,
        );
      }
      expect(
        TradeExecutionHelper.computeAllocationQty(
          isBuy: false,
          fraction: 1.0,
          availableCash: 100000.0,
          saleableQty: -50,
          unitPrice: 50.0,
        ),
        0,
      );
      expect(
        TradeExecutionHelper.allocationUsedPercent(
          currentQty: 0,
          maxAllocQty: 100,
        ),
        isNull,
      );
      expect(
        TradeExecutionHelper.allocationUsedPercent(
          currentQty: 10,
          maxAllocQty: 0,
        ),
        isNull,
      );
    });
  });

  group('Proof 2 — Buy Avg-Down & Sell Realized P&L Algebraic Identities', () {
    test('weighted average lies strictly in [min, max], conserves cost, and is scale-invariant (500 trials)', () {
      final rng = makeRng(201);
      for (var i = 0; i < 500; i++) {
        final oldQty = rng.nextInt(50000) + 1;
        final buyQty = rng.nextInt(50000) + 1;
        final oldAvg = (rng.nextInt(20000) + 1) / 10.0;
        final buyPrice = (rng.nextInt(20000) + 1) / 10.0;

        final preview = TradeExecutionHelper.computeBuyAvgPreview(
          buyPrice: buyPrice,
          buyQty: buyQty,
          currentQty: oldQty,
          currentAvg: oldAvg,
        )!;

        final lo = math.min(oldAvg, buyPrice);
        final hi = math.max(oldAvg, buyPrice);
        expect(preview.newAvg, greaterThanOrEqualTo(lo - 1e-9));
        expect(preview.newAvg, lessThanOrEqualTo(hi + 1e-9));

        // Exact cost conservation: newAvg * (oldQty + buyQty) == oldCost + buyCost.
        final totalCostBefore = oldQty * oldAvg + buyQty * buyPrice;
        final totalCostAfter = preview.newAvg * (oldQty + buyQty);
        expect(totalCostAfter, closeTo(totalCostBefore, 1e-4));

        // Directional sign law.
        if (buyPrice < oldAvg) expect(preview.delta, lessThan(0));
        if (buyPrice > oldAvg) expect(preview.delta, greaterThan(0));
        if (buyPrice == oldAvg) expect(preview.delta, 0.0);

        // Scale invariance: multiplying both quantities by k leaves newAvg unchanged.
        final scaled = TradeExecutionHelper.computeBuyAvgPreview(
          buyPrice: buyPrice,
          buyQty: buyQty * 7,
          currentQty: oldQty * 7,
          currentAvg: oldAvg,
        )!;
        expect(scaled.newAvg, closeTo(preview.newAvg, 1e-9));
      }
    });

    test('sell P&L preview is linear in qty, percent is qty-invariant, and break-even is exact 0 (500 trials)', () {
      final rng = makeRng(202);
      for (var i = 0; i < 500; i++) {
        final avgCost = (rng.nextInt(20000) + 1) / 10.0;
        final sellPrice = (rng.nextInt(20000) + 1) / 10.0;
        final qty = rng.nextInt(10000) + 1;

        final single = TradeExecutionHelper.computeSellPnlPreview(
          sellPrice: sellPrice,
          sellQty: qty,
          avgCost: avgCost,
        )!;
        final tripled = TradeExecutionHelper.computeSellPnlPreview(
          sellPrice: sellPrice,
          sellQty: qty * 3,
          avgCost: avgCost,
        )!;

        expect(tripled.pnlAmount, closeTo(single.pnlAmount * 3, 1e-5));
        expect(tripled.pnlPercent, closeTo(single.pnlPercent, 1e-9));

        if (sellPrice > avgCost) {
          expect(single.pnlAmount, greaterThan(0));
          expect(single.pnlPercent, greaterThan(0));
        } else if (sellPrice < avgCost) {
          expect(single.pnlAmount, lessThan(0));
          expect(single.pnlPercent, lessThan(0));
        } else {
          expect(single.pnlAmount, 0.0);
          expect(single.pnlPercent, 0.0);
        }

        // Exact break-even identity.
        final even = TradeExecutionHelper.computeSellPnlPreview(
          sellPrice: avgCost,
          sellQty: qty,
          avgCost: avgCost,
        )!;
        expect(even.pnlAmount, 0.0);
        expect(even.pnlPercent, 0.0);
      }

      // Invalid boundaries return null.
      expect(
        TradeExecutionHelper.computeSellPnlPreview(
          sellPrice: double.nan,
          sellQty: 10,
          avgCost: 50,
        ),
        isNull,
      );
      expect(
        TradeExecutionHelper.computeBuyAvgPreview(
          buyPrice: 50,
          buyQty: 0,
          currentQty: 10,
          currentAvg: 40,
        ),
        isNull,
      );
    });
  });

  group('Proof 3 — DSE/CSE 0.10 Tick-Size & Zero-Drift Integer-Cents Arithmetic', () {
    setUpAll(() async {
      await initTestStorage();
      initTestAppConfig();
    });

    tearDown(Get.reset);

    test('1,000 +0.10 increments followed by 1,000 -0.10 decrements have zero floating-point drift', () {
      final repo = _FakeHomeRepository();
      Get.put<HomeRepository>(repo);
      Get.put(MarketSocketService());
      Get.put(CompaniesController());
      Get.put(MarketIndexController(repo));
      Get.put(
        WebSocketService(
          connector: FakeChannel.new,
          onlineChanges: const Stream.empty(),
        ),
      );
      final home = Get.put<HomeController>(_QuietHomeController(repo));

      const seeds = [0.0, 0.1, 0.2, 12.3, 99.9, 301.5, 1499.9];
      for (final start in seeds) {
        home.setInitialPrice(start);
        expect(home.tradPriceTextEditField.text, start.toStringAsFixed(2));

        for (var k = 0; k < 1000; k++) {
          home.incrementTradValue();
        }
        expect(
          home.tradPriceTextEditField.text,
          (start + 100.0).toStringAsFixed(2),
          reason: 'drift after +1000 ticks from $start',
        );

        for (var k = 0; k < 1000; k++) {
          home.decrementTradValue();
        }
        expect(
          home.tradPriceTextEditField.text,
          start.toStringAsFixed(2),
          reason: 'drift after -1000 ticks back to $start',
        );
      }

      // Clamping floor at zero: decrementing from 0.00 never goes negative.
      home.setInitialPrice(0.0);
      for (var k = 0; k < 20; k++) {
        home.decrementTradValue();
      }
      expect(home.tradPriceTextEditField.text, '0.00');
    });

    test('exhaustive 0.10 tick formatter accepts every .d / .d0 and blocks every off-tick .d1..d9', () {
      const zeroFormatter = ZeroPriceInputFormatter();
      final tickFormatter = FilteringTextInputFormatter.allow(
        RegExp(r'^\d*\.?(?:\d0?)?'),
      );

      String apply(String oldText, String newText) {
        var val = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: newText.length),
        );
        final oldVal = TextEditingValue(
          text: oldText,
          selection: TextSelection.collapsed(offset: oldText.length),
        );
        val = zeroFormatter.formatEditUpdate(oldVal, val);
        val = tickFormatter.formatEditUpdate(oldVal, val);
        return val.text;
      }

      for (var d1 = 0; d1 <= 9; d1++) {
        expect(apply('100.', '100.$d1'), '100.$d1');
        expect(apply('100.$d1', '100.${d1}0'), '100.${d1}0');
        for (var d2 = 1; d2 <= 9; d2++) {
          expect(
            apply('100.$d1', '100.$d1$d2'),
            '100.$d1',
            reason: 'off-tick 100.$d1$d2 must be blocked',
          );
        }
      }
    });
  });

  group('Proof 4 — Portfolio Valuation, P&L & Sector Weight Conservation', () {
    setUpAll(initTestStorage);
    setUp(clearTestStorage);
    tearDown(Get.reset);

    test('conservation identities hold across 200 randomized multi-board portfolios', () async {
      initTestAppConfig();
      final repo = _FakeHomeRepository();
      Get.put<HomeRepository>(repo);
      Get.put(ExchangeService());
      Get.put(MarketSocketService());
      Get.put(CompaniesController());
      Get.put(MarketIndexController(repo));
      Get.put(
        WebSocketService(
          connector: FakeChannel.new,
          onlineChanges: const Stream.empty(),
        ),
      );
      Get.put<CseMarketService>(CseMarketService());
      final home = Get.put<HomeController>(_QuietHomeController(repo));
      final pos = Get.put<PositionController>(_QuietPositionController());

      final rng = makeRng(401);
      const boards = ['PUBLIC', 'SPUBLIC', 'ATB'];
      const sectors = ['Bank', 'Pharma', 'Telecom', 'IT', 'Fuel', '', null];

      for (var trial = 0; trial < 200; trial++) {
        final count = rng.nextInt(12) + 1;
        final markets = <MarketModel>[];
        final holdings = <PositionModel>[];
        var expectedInvest = 0.0;
        var expectedMarketVal = 0.0;
        var expectedDayPnl = 0.0;
        var expectedPrevVal = 0.0;
        var expectedRealized = 0.0;

        for (var k = 0; k < count; k++) {
          final isin = 'BD00${trial}_$k';
          final board = boards[rng.nextInt(boards.length)];
          final sector = sectors[rng.nextInt(sectors.length)];
          final ref = (rng.nextInt(5000) + 10) / 10.0;
          final untraded = rng.nextInt(5) == 0;
          final last = untraded ? null : (rng.nextInt(5000) + 10) / 10.0;
          final qty = rng.nextInt(10) == 0 ? 0 : (rng.nextInt(2000) + 1);
          final avg = (rng.nextInt(5000) + 10) / 10.0;
          final totalCost = qty * avg;
          final realized = (rng.nextDouble() - 0.5) * 20000;

          final market = MarketModel(
            orderBook: 1000 + k,
            isinCode: isin,
            shortName: 'SYM$k',
            sector: sector,
            group: board,
            last: last,
            reference: ref,
          );
          markets.add(market);
          holdings.add(
            PositionModel(
              id: k + 1,
              isin: isin,
              securityCode: 'SYM$k',
              totalQty: qty,
              sellablePosition: qty,
              avgPrice: avg,
              totalCost: totalCost,
              realizedPnl: realized,
            ),
          );

          expectedInvest += totalCost;
          final activeLast = market.activeLast;
          expectedMarketVal += qty * activeLast;
          if (qty > 0 && activeLast > 0 && market.previousClose > 0) {
            expectedDayPnl += (activeLast - market.previousClose) * qty;
            expectedPrevVal += market.previousClose * qty;
          }
          expectedRealized += realized;
        }

        home.marketList.assignAll(markets);
        pos.positions = PositionResponse(data: holdings);
        // PositionController caches its O(1) ISIN index per microtask; flush
        // between synthetic portfolio snapshots just like real socket ticks.
        await Future<void>.microtask(() {});

        // Fundamental portfolio identities.
        expect(pos.totalInvestment, closeTo(expectedInvest, 1e-4));
        expect(pos.currentPortfolioValue, closeTo(expectedMarketVal, 1e-4));
        expect(
          pos.totalUnrealizedPnL,
          closeTo(pos.currentPortfolioValue - pos.totalInvestment, 1e-6),
        );
        if (pos.totalInvestment > 0) {
          expect(
            pos.totalUnrealizedPnLPercentage,
            closeTo((pos.totalUnrealizedPnL / pos.totalInvestment) * 100, 1e-6),
          );
        } else {
          expect(pos.totalUnrealizedPnLPercentage, 0.0);
        }

        // Day P&L & Realized P&L identities.
        expect(pos.totalDayPnL, closeTo(expectedDayPnl, 1e-4));
        expect(pos.totalRealizedPnL, closeTo(expectedRealized, 1e-4));
        if (expectedPrevVal > 0) {
          expect(
            pos.totalDayPnLPercentage,
            closeTo((expectedDayPnl / expectedPrevVal) * 100, 1e-6),
          );
        } else {
          expect(pos.totalDayPnLPercentage, 0.0);
        }

        // Sector allocation conservation law: Σ weight% == 100% and Σ value == portfolio value.
        final slices = pos.sectorAllocation;
        if (pos.currentPortfolioValue > 0) {
          final weightSum = slices.fold<double>(
            0.0,
            (sum, s) => sum + s.weightPercent,
          );
          final valueSum = slices.fold<double>(
            0.0,
            (sum, s) => sum + s.marketValue,
          );
          expect(weightSum, closeTo(100.0, 1e-7));
          expect(valueSum, closeTo(pos.currentPortfolioValue, 1e-4));
          for (var j = 1; j < slices.length; j++) {
            expect(
              slices[j - 1].marketValue,
              greaterThanOrEqualTo(slices[j].marketValue),
            );
          }
        } else {
          expect(slices, isEmpty);
        }
      }
    });
  });

  group('Proof 5 — Order Fill Progress & Open Orders Conservation', () {
    test('fillProgress is strictly in [0, 1], executedQty >= 0, and formatFillPercent is exact (500 trials)', () {
      final rng = makeRng(501);
      const rawExecs = [null, '', '0%', '3.75%', '100%', '150%', '-10%', 'NaN'];
      const statuses = [null, 'NEW', 'PARTIALLY_FILLED', 'FILLED', 'CANCELED'];

      for (var i = 0; i < 500; i++) {
        final sent = rng.nextInt(1500) - 100; // includes <= 0
        final cum = rng.nextBool() ? null : rng.nextInt(1800) - 50;
        final order = UserOrder(
          sentQty: sent,
          cumQty: cum,
          execution: rawExecs[rng.nextInt(rawExecs.length)],
          orderStatus: statuses[rng.nextInt(statuses.length)],
        );

        final p = OrderListViewCache.fillProgress(order);
        final exec = OrderListViewCache.executedQty(order);
        final label = OrderListViewCache.formatFillPercent(order);

        expect(p.isFinite, isTrue);
        expect(p, greaterThanOrEqualTo(0.0));
        expect(p, lessThanOrEqualTo(1.0));
        expect(exec, greaterThanOrEqualTo(0));
        expect(label.endsWith('%'), isTrue);
        expect(label.contains('NaN'), isFalse);
        expect(label.contains('Infinity'), isFalse);
      }

      // Exact fractional display proofs.
      expect(
        OrderListViewCache.formatFillPercent(
          UserOrder(sentQty: 80, cumQty: 3),
        ),
        '3.75%',
      );
      expect(
        OrderListViewCache.formatFillPercent(
          UserOrder(sentQty: 100, cumQty: 40),
        ),
        '40%',
      );
      expect(
        OrderListViewCache.formatFillPercent(
          UserOrder(sentQty: 100, cumQty: 0),
        ),
        '0%',
      );
      expect(
        OrderListViewCache.formatFillPercent(
          UserOrder(sentQty: 100, cumQty: 100),
        ),
        '100%',
      );
    });

    test('open order summary conserves BUY + SELL counts and non-negative quantities (200 trials)', () {
      final rng = makeRng(502);
      for (var i = 0; i < 200; i++) {
        final n = rng.nextInt(25);
        final orders = <UserOrder>[];
        var expBuy = 0;
        var expSell = 0;
        for (var k = 0; k < n; k++) {
          final isBuy = rng.nextBool();
          if (isBuy) {
            expBuy++;
          } else {
            expSell++;
          }
          final sent = rng.nextInt(500) + 1;
          final cum = rng.nextInt(sent);
          orders.add(
            UserOrder(
              side: isBuy ? 'BUY' : 'SELL',
              sentQty: sent,
              cumQty: cum,
              leavesQty: sent - cum,
            ),
          );
        }
        final summary = TradeExecutionHelper.summarizeOpenOrders(orders);
        expect(summary.buyCount, expBuy);
        expect(summary.sellCount, expSell);
        expect(summary.buyCount + summary.sellCount, summary.totalCount);
        expect(summary.buyQty, greaterThanOrEqualTo(0));
        expect(summary.sellQty, greaterThanOrEqualTo(0));
      }
    });
  });

  group('Proof 6 — Market Depth Best-Ask / Best-Bid & Auto-Price Optimality', () {
    test('bestAsk is exact minimum positive ask and bestBid is exact maximum positive bid (300 trials)', () {
      final rng = makeRng(601);
      const dummyMarket = MarketModel(orderBook: 101, shortName: 'GP', last: 250);

      for (var i = 0; i < 300; i++) {
        final asks = List.generate(
          rng.nextInt(10),
          (_) => MarketDepthModel(
            p: rng.nextInt(5) == 0 ? 0.0 : (rng.nextInt(5000) - 200) / 10.0,
            q: rng.nextInt(500),
          ),
        );
        final bids = List.generate(
          rng.nextInt(10),
          (_) => MarketDepthModel(
            p: rng.nextInt(5) == 0 ? 0.0 : (rng.nextInt(5000) - 200) / 10.0,
            q: rng.nextInt(500),
          ),
        );

        final bestAsk = TradeMixin.bestAsk(asks);
        final bestBid = TradeMixin.bestBid(bids);
        final posAsks = asks.map((e) => e.p).whereType<double>().where((p) => p > 0);
        final posBids = bids.map((e) => e.p).whereType<double>().where((p) => p > 0);

        if (posAsks.isEmpty) {
          expect(bestAsk, isNull);
        } else {
          expect(bestAsk, posAsks.reduce(math.min));
        }
        if (posBids.isEmpty) {
          expect(bestBid, isNull);
        } else {
          expect(bestBid, posBids.reduce(math.max));
        }

        // Limit always returns null; Market and Market At Best always agree.
        for (final side in [SideType2.BUY, SideType2.SELL]) {
          expect(
            TradeMixin.resolveAutoOrderPriceInfo(
              orderType: 'Limit',
              side: side,
              market: dummyMarket,
              bestBuy: bestAsk,
              bestSell: bestBid,
            ),
            isNull,
          );
          final marketInfo = TradeMixin.resolveAutoOrderPriceInfo(
            orderType: 'Market',
            side: side,
            market: dummyMarket,
            bestBuy: bestAsk,
            bestSell: bestBid,
          )!;
          final mabInfo = TradeMixin.resolveAutoOrderPriceInfo(
            orderType: 'Market At Best',
            side: side,
            market: dummyMarket,
            bestBuy: bestAsk,
            bestSell: bestBid,
          )!;
          expect(marketInfo.price, mabInfo.price);
          expect(marketInfo.sourceTag, mabInfo.sourceTag);
          expect(marketInfo.price.isFinite, isTrue);
          expect(marketInfo.price, greaterThanOrEqualTo(0.0));
        }
      }
    });
  });

  group('Proof 7 — Bangladesh Number Formatting Round-Trip & Adversarial Safety', () {
    test('bdFormat round-trips 300 random amounts within 0.005 and handles NaN/Inf/null safely', () {
      final rng = makeRng(701);
      for (var i = 0; i < 300; i++) {
        final raw = (rng.nextDouble() - 0.3) * 100_000_000;
        final formatted = NumberFormatter.bdFormat(raw);
        expect(formatted.contains('NaN'), isFalse);
        expect(formatted.contains('Infinity'), isFalse);
        final parsed = double.parse(formatted.replaceAll(',', ''));
        expect(parsed, closeTo(raw, 0.0051));
      }

      const adversarial = <dynamic>[
        null,
        '',
        'abc',
        double.nan,
        double.infinity,
        double.negativeInfinity,
        '-1,23,456.78',
      ];
      for (final v in adversarial) {
        final bd = NumberFormatter.bdFormat(v);
        final smart = NumberFormatter.smartMarketFormat(v);
        final cr = NumberFormatter.croreFormat(v);
        for (final s in [bd, smart, cr]) {
          expect(s.contains('NaN'), isFalse);
          expect(s.contains('Infinity'), isFalse);
        }
      }
    });
  });
}
