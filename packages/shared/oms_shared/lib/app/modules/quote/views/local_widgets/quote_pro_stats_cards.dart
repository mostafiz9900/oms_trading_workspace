import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../data/models/response/companies_model.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../global_widgets/info_tooltip_icon.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import 'quote_ui_helper.dart';

/// Shared pure formatting helpers for Quote fundamentals so both the classic
/// wrap view and the pro card view display consistent, financially accurate
/// numbers and units.
abstract final class QuoteFundamentalsFormat {
  static double? effectiveEpsTtm(Fundamentals? f) {
    if (f == null) return null;
    if (f.epsTtm != null) return f.epsTtm;
    return f.eps?.ann;
  }

  static String formatFixed(double? value, {int decimals = 2}) {
    if (value == null || !value.isFinite) return '--';
    return value.toStringAsFixed(decimals);
  }

  static String formatPercent(double? value, {int decimals = 2}) {
    if (value == null || !value.isFinite) return '--';
    return '${value.toStringAsFixed(decimals)}%';
  }

  static String formatDividend(Fundamentals? f) {
    if (f == null) return '--';
    final cash = f.cashDividend ?? 0.0;
    final stock = f.stockDividend ?? 0.0;
    String trimNum(double n) =>
        n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(1);
    if (cash > 0 && stock > 0) {
      return '${trimNum(cash)}% C, ${trimNum(stock)}% S';
    }
    if (cash > 0) return '${trimNum(cash)}% Cash';
    if (stock > 0) return '${trimNum(stock)}% Stock';
    final legacy = f.dividend ?? 0.0;
    if (legacy > 0) return '${trimNum(legacy)}% Cash';
    return '--';
  }

  static String? dividendTooltip(Fundamentals? f) {
    if (f == null) return null;
    final cash = f.cashDividend ?? 0.0;
    final stock = f.stockDividend ?? 0.0;
    if (cash > 0 && stock > 0) {
      String trimNum(double n) =>
          n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(1);
      return 'Cash Dividend: ${trimNum(cash)}%\nStock Dividend: ${trimNum(stock)}%';
    }
    return null;
  }

  static String formatPNav(double activePrice, double? nav) {
    if (activePrice <= 0 || nav == null || nav <= 0) return '--';
    return (activePrice / nav).toStringAsFixed(2);
  }

  static String formatCroreOrDash(num? value) {
    if (value == null || value == 0) return '--';
    return NumberFormatter.smartMarketFormat(value);
  }

  static String? volumeStrengthChip(MarketModel m) {
    final vol = m.volume ?? 0;
    final avg = (m.month1AvgVol != null && m.month1AvgVol! > 0)
        ? m.month1AvgVol!
        : (m.wk1AvgVol ?? 0.0);
    if (vol <= 0 || avg <= 0) return null;
    final ratio = vol / avg;
    if (!ratio.isFinite || ratio <= 0) return null;
    return '${ratio.toStringAsFixed(1)}x';
  }

  static String yearSuffix(int? year) => year == null ? '' : '-$year';

  /// Compact 2-digit year label for table headers, e.g. `2025` -> ` '25`.
  static String shortYear(int? year) {
    if (year == null) return '';
    final s = '$year';
    return s.length >= 2 ? " '${s.substring(s.length - 2)}" : ' $s';
  }
}

/// Pro-level StockNow / Zerodha Kite / Webull inspired grouped stats cards:
/// 1. Trading & Range (side-by-side Day & 52W range bars with L/H anchors,
///    non-redundant 4x2 trading stats, Circuit pills, labeled Order Pressure)
/// 2. Valuation & Capital (jargon-free tooltips, smart units, hides empty
///    capital row when unavailable)
/// 3. Collapsible EPS & Cash Flow comparison mini-table (zero label truncation)
class QuoteProStatsCards extends StatefulWidget {
  const QuoteProStatsCards({super.key, required this.homeCon});

  final HomeController homeCon;

  @override
  State<QuoteProStatsCards> createState() => _QuoteProStatsCardsState();
}

class _QuoteProStatsCardsState extends State<QuoteProStatsCards> {
  Color? _signedColor(BuildContext context, double? value) {
    if (value == null || !value.isFinite) return null;
    if (value > 0) return QuoteUIHelper.positiveColor(context);
    if (value < 0) return QuoteUIHelper.negativeColor(context);
    return null;
  }

  Color? _priceVsRefColor(BuildContext context, double? price, double? ref) {
    if (price == null || ref == null || price <= 0 || ref <= 0) return null;
    if (price > ref) return QuoteUIHelper.positiveColor(context);
    if (price < ref) return QuoteUIHelper.negativeColor(context);
    return null;
  }

  ({int buy, int sell, String sourceLabel}) _orderPressure(
    HomeController home,
    MarketModel m,
  ) {
    final bp = m.buyPending ?? 0;
    final sp = m.sellPending ?? 0;
    if (bp > 0 || sp > 0) {
      return (buy: bp, sell: sp, sourceLabel: 'Live Order Book');
    }

    var depthBuy = 0;
    for (final b in home.shownMarket.buys) {
      depthBuy += b.q ?? 0;
    }
    var depthSell = 0;
    for (final s in home.shownMarket.sells) {
      depthSell += s.q ?? 0;
    }
    return (buy: depthBuy, sell: depthSell, sourceLabel: 'Live Order Book');
  }

  @override
  Widget build(BuildContext context) {
    final homeCon = widget.homeCon;
    final mData = homeCon.marketData;
    final cData = homeCon.company;
    final f = cData?.fundamentals;
    final bool isLoadingCompany = homeCon.isCompanyLoading && cData == null;

    final epsTtm = QuoteFundamentalsFormat.effectiveEpsTtm(f);

    final has1MAvg = mData.month1AvgVol != null && mData.month1AvgVol! > 0;
    final avgVol = has1MAvg ? mData.month1AvgVol : mData.wk1AvgVol;
    final volChip = QuoteFundamentalsFormat.volumeStrengthChip(mData);

    final upColor = QuoteUIHelper.positiveColor(context);
    final downColor = QuoteUIHelper.negativeColor(context);
    final ltp = mData.activePrice;
    final dayDelta = ltp - (mData.reference ?? 0.0);
    final dayMarkerColor = dayDelta > 0
        ? upColor
        : (dayDelta < 0 ? downColor : Theme.of(context).colorScheme.primary);

    final hasDayRange =
        (mData.low ?? 0) > 0 &&
        (mData.high ?? 0) > 0 &&
        mData.high! >= mData.low!;
    final has52WRange =
        (mData.wk52Low ?? 0) > 0 &&
        (mData.wk52High ?? 0) > 0 &&
        mData.wk52High! >= mData.wk52Low!;

    final hasCapitalData =
        isLoadingCompany ||
        (f?.marketCap != null && f!.marketCap! > 0) ||
        (f?.paidUpCap != null && f!.paidUpCap! > 0) ||
        (f?.ttlShare != null && f!.ttlShare! > 0) ||
        (f?.faceValue != null && f!.faceValue! > 0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final int cols =
            (constraints.maxWidth < 340 ||
                (constraints.maxWidth < 400 && textScale >= 1.35))
            ? 2
            : 4;

        // Universal plain-language trading summary for beginners & pros alike:
        // Row 1: OHLC (Open, High, Low, Prev Close)
        // Row 2: Activity (Volume, Trade Value, Trades, Avg Price)
        final String? volumeTooltip = (avgVol != null && avgVol > 0)
            ? '${has1MAvg ? '1-Month' : '1-Week'} Avg Vol: '
                  '${NumberFormatter.bdFormat(avgVol.round(), decimalPlaces: 0)}'
                  '${volChip != null ? ' ($volChip of avg)' : ''}'
            : null;
        final tradingItems = <_StatCellData>[
          _StatCellData(
            label: 'Open',
            value: NumberFormatter.bdFormat(mData.open ?? 0.0),
            valueColor: _priceVsRefColor(context, mData.open, mData.reference),
          ),
          _StatCellData(
            label: 'High',
            value: NumberFormatter.bdFormat(mData.high ?? 0.0),
            valueColor: _priceVsRefColor(context, mData.high, mData.reference),
          ),
          _StatCellData(
            label: 'Low',
            value: NumberFormatter.bdFormat(mData.low ?? 0.0),
            valueColor: _priceVsRefColor(context, mData.low, mData.reference),
          ),
          _StatCellData(
            label: 'Prev Close',
            value: NumberFormatter.bdFormat(mData.reference ?? 0.0),
            infoText: "Yesterday's Closing Price (YCP)",
          ),
          _StatCellData(
            label: 'Volume',
            value: NumberFormatter.bdFormat(
              mData.volume ?? 0,
              decimalPlaces: 0,
            ),
            infoText: volumeTooltip,
          ),
          _StatCellData(
            label: 'Trade Value',
            value: NumberFormatter.smartMarketFormat(mData.val ?? 0),
          ),
          _StatCellData(
            label: 'Trades',
            value: NumberFormatter.bdFormat(
              mData.trades ?? 0,
              decimalPlaces: 0,
            ),
          ),
          _StatCellData(
            label: 'Avg Price',
            value: (mData.vwap != null && mData.vwap! > 0)
                ? NumberFormatter.bdFormat(mData.vwap!)
                : '--',
            infoText: 'Volume-Weighted Average Price (VWAP)',
          ),
        ];

        final valuationItems = <_StatCellData>[
          _StatCellData(
            label: 'P/E (TTM)',
            value: QuoteFundamentalsFormat.formatFixed(f?.peTtm),
            isLoading: isLoadingCompany,
            infoText: isLoadingCompany
                ? 'Loading fundamentals...'
                : 'Trailing 12-Month P/E: ${QuoteFundamentalsFormat.formatFixed(f?.peTtm)}'
                      '${f?.peAudited != null ? '\nAudited P/E: ${f!.peAudited!.toStringAsFixed(2)}' : ''}',
          ),
          _StatCellData(
            label: 'Audited P/E',
            value: QuoteFundamentalsFormat.formatFixed(f?.peAudited),
            isLoading: isLoadingCompany,
          ),
          _StatCellData(
            label: 'EPS (TTM)',
            value: QuoteFundamentalsFormat.formatFixed(epsTtm),
            isLoading: isLoadingCompany,
            valueColor: _signedColor(context, epsTtm),
          ),
          _StatCellData(
            label: 'NAV',
            value: QuoteFundamentalsFormat.formatFixed(f?.nav),
            isLoading: isLoadingCompany,
          ),
          _StatCellData(
            label: 'P/NAV',
            value: QuoteFundamentalsFormat.formatPNav(ltp, f?.nav),
            isLoading: isLoadingCompany,
            infoText: 'Price to Net Asset Value (P/B Ratio)',
          ),
          _StatCellData(
            label: 'Div${QuoteFundamentalsFormat.yearSuffix(f?.divYear)}',
            value: QuoteFundamentalsFormat.formatDividend(f),
            isLoading: isLoadingCompany,
            infoText: QuoteFundamentalsFormat.dividendTooltip(f),
          ),
          _StatCellData(
            label: 'Div Yield',
            value: QuoteFundamentalsFormat.formatPercent(f?.divYield),
            isLoading: isLoadingCompany,
          ),
          _StatCellData(
            label: 'Yr End',
            value: f?.yrEnd?.isNotEmpty == true ? f!.yrEnd! : '--',
            isLoading: isLoadingCompany,
          ),
          if (hasCapitalData) ...[
            _StatCellData(
              label: 'Market Cap',
              value: QuoteFundamentalsFormat.formatCroreOrDash(f?.marketCap),
              isLoading: isLoadingCompany,
            ),
            _StatCellData(
              label: 'Paid-up Cap',
              value: QuoteFundamentalsFormat.formatCroreOrDash(f?.paidUpCap),
              isLoading: isLoadingCompany,
            ),
            _StatCellData(
              label: 'Ttl Share',
              value: QuoteFundamentalsFormat.formatCroreOrDash(f?.ttlShare),
              isLoading: isLoadingCompany,
              infoText: isLoadingCompany
                  ? 'Loading fundamentals...'
                  : 'Total Shares: ${QuoteFundamentalsFormat.formatCroreOrDash(f?.ttlShare)}'
                        '${f?.authCap != null ? '\nAuth Cap: ${QuoteFundamentalsFormat.formatCroreOrDash(f?.authCap)}' : ''}',
            ),
            _StatCellData(
              label: 'Face Value',
              value: f?.faceValue != null ? '${f!.faceValue}' : '--',
              isLoading: isLoadingCompany,
            ),
          ],
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StatsGroupCard(
              title: "TODAY'S TRADING",
              columns: cols,
              items: tradingItems,
              trailing: (hasDayRange || has52WRange)
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: dayMarkerColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'LTP ${NumberFormatter.bdFormat(ltp)}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: dayMarkerColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ],
                    )
                  : null,
              footer: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasDayRange || has52WRange) ...[
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      color: context.dividerColor.withValues(alpha: 0.45),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (hasDayRange)
                          Expanded(
                            child: _PriceRangeBar(
                              key: const Key('quote_day_range_bar'),
                              label: "Today's Range",
                              low: mData.low!,
                              high: mData.high!,
                              current: ltp,
                              markerColor: dayMarkerColor,
                            ),
                          ),
                        if (hasDayRange && has52WRange)
                          const SizedBox(width: 12),
                        if (has52WRange)
                          Expanded(
                            child: _PriceRangeBar(
                              key: const Key('quote_52w_range_bar'),
                              label: '52-Week Range',
                              low: mData.wk52Low!,
                              high: mData.wk52High!,
                              current: ltp,
                              markerColor: Theme.of(
                                context,
                              ).colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  _CircuitLimitsBar(
                    circuitLow: NumberFormatter.bdFormat(mData.dl ?? 0.0),
                    circuitUp: NumberFormatter.bdFormat(mData.dh ?? 0.0),
                  ),
                  VisibleGetBuilder<HomeController>(
                    id: 'market_depth',
                    builder: (depthCon) {
                      final pressure = _orderPressure(
                        depthCon,
                        depthCon.marketData,
                      );
                      if (pressure.buy <= 0 && pressure.sell <= 0) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _OrderPressureBar(
                          buyQty: pressure.buy,
                          sellQty: pressure.sell,
                          sourceLabel: pressure.sourceLabel,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _StatsGroupCard(
              title: 'VALUATION & CAPITAL',
              columns: cols,
              items: valuationItems,
            ),
            const SizedBox(height: 8),
            QuoteEpsCashFlowCard(
              fundamentals: f,
              isLoading: isLoadingCompany,
            ),
          ],
        );
      },
    );
  }
}

/// Shared collapsible 5-column EPS & NOCFPS comparison card used by both
/// the Classic wrap view and the Pro cards view.
class QuoteEpsCashFlowCard extends StatefulWidget {
  const QuoteEpsCashFlowCard({
    super.key,
    required this.fundamentals,
    required this.isLoading,
  });

  final Fundamentals? fundamentals;
  final bool isLoading;

  @override
  State<QuoteEpsCashFlowCard> createState() => _QuoteEpsCashFlowCardState();
}

class _QuoteEpsCashFlowCardState extends State<QuoteEpsCashFlowCard> {
  bool _expanded = true;

  Color? _signedColor(BuildContext context, double? value) {
    if (value == null || !value.isFinite) return null;
    if (value > 0) return QuoteUIHelper.positiveColor(context);
    if (value < 0) return QuoteUIHelper.negativeColor(context);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final epsAnn = widget.fundamentals?.eps?.ann;
    return _StatsGroupCard(
      title: 'EPS & CASH FLOW (BDT)',
      columns: 4,
      items: const [],
      trailing: InkWell(
        key: const Key('quote_pro_quarterly_toggle'),
        borderRadius: BorderRadius.circular(4),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_expanded && !widget.isLoading) ...[
                Text(
                  'Ann EPS: ${QuoteFundamentalsFormat.formatFixed(epsAnn)}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _signedColor(context, epsAnn) ?? context.textColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Icon(
                _expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: QuoteUIHelper.labelColor(context),
              ),
            ],
          ),
        ),
      ),
      footer: _expanded
          ? _EarningsCashFlowTable(
              fundamentals: widget.fundamentals,
              isLoading: widget.isLoading,
            )
          : null,
    );
  }
}

/// Clean 5-column comparison mini-table for EPS & NOCFPS across Ann / Q1 / Q2 / Q3.
/// Eliminates repeated `EPS`/`NOCFPS` prefixes so labels never truncate on phones.
class _EarningsCashFlowTable extends StatelessWidget {
  const _EarningsCashFlowTable({
    required this.fundamentals,
    required this.isLoading,
  });

  final Fundamentals? fundamentals;
  final bool isLoading;

  Color? _signedColor(BuildContext context, double? v) {
    if (v == null || !v.isFinite) return null;
    if (v > 0) return QuoteUIHelper.positiveColor(context);
    if (v < 0) return QuoteUIHelper.negativeColor(context);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = QuoteUIHelper.labelColor(context);
    final dividerColor = context.dividerColor.withValues(alpha: 0.45);
    final eps = fundamentals?.eps;
    final nocfps = fundamentals?.nocfps;

    final epsAnnYear =
        eps?.annYear ??
        eps?.details?.ann?.year ??
        fundamentals?.annYear ??
        fundamentals?.years?.ann ??
        fundamentals?.epsYear;
    final epsQ1Year =
        eps?.q1Year ??
        eps?.details?.q1?.year ??
        fundamentals?.q1Year ??
        fundamentals?.years?.q1;
    final epsQ2Year =
        eps?.q2Year ??
        eps?.details?.q2?.year ??
        fundamentals?.q2Year ??
        fundamentals?.years?.q2;
    final epsQ3Year =
        eps?.q3Year ??
        eps?.details?.q3?.year ??
        fundamentals?.q3Year ??
        fundamentals?.years?.q3;

    final nocAnnYear =
        nocfps?.annYear ??
        nocfps?.details?.ann?.year ??
        fundamentals?.years?.nocfpsAnn ??
        fundamentals?.nocfpsYear;
    final nocQ1Year = nocfps?.q1Year ?? nocfps?.details?.q1?.year;
    final nocQ2Year = nocfps?.q2Year ?? nocfps?.details?.q2?.year;
    final nocQ3Year = nocfps?.q3Year ?? nocfps?.details?.q3?.year;

    final annYear = epsAnnYear ?? nocAnnYear;
    final q1Year = epsQ1Year ?? nocQ1Year;
    final q2Year = epsQ2Year ?? nocQ2Year;
    final q3Year = epsQ3Year ?? nocQ3Year;

    Widget headerCell(String text, {bool left = false}) => Text(
      text,
      textAlign: left ? TextAlign.left : TextAlign.right,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall?.copyWith(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        color: muted,
      ),
    );

    Widget valueCell(
      double? val,
      double? diff, {
      int? cellYear,
      int? columnYear,
    }) {
      if (isLoading) {
        return Align(
          alignment: Alignment.centerRight,
          child: Container(
            width: 30,
            height: 11,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        );
      }
      final hasDiff = diff != null && diff.isFinite && diff != 0;
      final diffColor = hasDiff
          ? (diff > 0
                ? QuoteUIHelper.positiveColor(context)
                : QuoteUIHelper.negativeColor(context))
          : null;
      final String? yearMismatch =
          (cellYear != null && columnYear != null && cellYear != columnYear)
          ? QuoteFundamentalsFormat.shortYear(cellYear).trim()
          : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            QuoteFundamentalsFormat.formatFixed(val),
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11.8,
              fontWeight: FontWeight.w700,
              color: _signedColor(context, val) ?? context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (hasDiff || yearMismatch != null)
            Text.rich(
              TextSpan(
                children: [
                  if (hasDiff)
                    TextSpan(
                      text: '${diff > 0 ? '+' : ''}${diff.toStringAsFixed(2)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.2,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: diffColor?.withValues(alpha: 0.85),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  if (hasDiff && yearMismatch != null) const TextSpan(text: ' '),
                  if (yearMismatch != null)
                    TextSpan(
                      text: yearMismatch,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 8.8,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      );
    }

    Widget metricRow(
      String label,
      List<({double? val, double? diff, int? cellYear, int? colYear})> entries, {
      String? info,
    }) => Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 24,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: context.textColor,
                  ),
                ),
              ),
              if (info != null) ...[
                const SizedBox(width: 2),
                InfoTooltipIcon(
                  infoText: info,
                  size: 12,
                  color: theme.colorScheme.primary,
                ),
              ],
            ],
          ),
        ),
        for (final e in entries)
          Expanded(
            flex: 19,
            child: valueCell(
              e.val,
              e.diff,
              cellYear: e.cellYear,
              columnYear: e.colYear,
            ),
          ),
      ],
    );

    return Column(
      key: const Key('quote_eps_nocfps_table'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(flex: 24, child: headerCell('Period', left: true)),
            Expanded(
              flex: 19,
              child: headerCell('Ann${QuoteFundamentalsFormat.shortYear(annYear)}'),
            ),
            Expanded(
              flex: 19,
              child: headerCell('Q1${QuoteFundamentalsFormat.shortYear(q1Year)}'),
            ),
            Expanded(
              flex: 19,
              child: headerCell('Q2${QuoteFundamentalsFormat.shortYear(q2Year)}'),
            ),
            Expanded(
              flex: 19,
              child: headerCell('Q3${QuoteFundamentalsFormat.shortYear(q3Year)}'),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Divider(height: 1, thickness: 0.6, color: dividerColor),
        const SizedBox(height: 6),
        metricRow(
          'EPS',
          [
            (
              val: eps?.ann ?? eps?.details?.ann?.val,
              diff: eps?.details?.ann?.diff,
              cellYear: epsAnnYear,
              colYear: annYear,
            ),
            (
              val: eps?.q1 ?? eps?.details?.q1?.val,
              diff: eps?.details?.q1?.diff,
              cellYear: epsQ1Year,
              colYear: q1Year,
            ),
            (
              val: eps?.q2 ?? eps?.details?.q2?.val,
              diff: eps?.details?.q2?.diff,
              cellYear: epsQ2Year,
              colYear: q2Year,
            ),
            (
              val: eps?.q3 ?? eps?.details?.q3?.val,
              diff: eps?.details?.q3?.diff,
              cellYear: epsQ3Year,
              colYear: q3Year,
            ),
          ],
          info: 'Earnings Per Share (BDT)\nSub-value shows YoY change',
        ),
        const SizedBox(height: 6),
        Divider(height: 1, thickness: 0.6, color: dividerColor),
        const SizedBox(height: 6),
        metricRow(
          'NOCFPS',
          [
            (
              val: nocfps?.ann ?? nocfps?.details?.ann?.val,
              diff: nocfps?.details?.ann?.diff,
              cellYear: nocAnnYear,
              colYear: annYear,
            ),
            (
              val: nocfps?.q1 ?? nocfps?.details?.q1?.val,
              diff: nocfps?.details?.q1?.diff,
              cellYear: nocQ1Year,
              colYear: q1Year,
            ),
            (
              val: nocfps?.q2 ?? nocfps?.details?.q2?.val,
              diff: nocfps?.details?.q2?.diff,
              cellYear: nocQ2Year,
              colYear: q2Year,
            ),
            (
              val: nocfps?.q3 ?? nocfps?.details?.q3?.val,
              diff: nocfps?.details?.q3?.diff,
              cellYear: nocQ3Year,
              colYear: q3Year,
            ),
          ],
          info:
              'Net Operating Cash Flow Per Share (BDT)\nSub-value shows YoY change',
        ),
      ],
    );
  }
}

/// Visual read-only range bar showing where LTP sits between Low and High
/// with explicit `L` / `H` anchors (Zerodha Kite / Webull / TradingView pattern).
class _PriceRangeBar extends StatelessWidget {
  const _PriceRangeBar({
    super.key,
    required this.label,
    required this.low,
    required this.high,
    required this.current,
    required this.markerColor,
  });

  final String label;
  final double low;
  final double high;
  final double current;
  final Color markerColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = QuoteUIHelper.labelColor(context);
    final span = high - low;
    final double fraction = span <= 0
        ? 0.5
        : ((current - low) / span).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 9.8,
            fontWeight: FontWeight.w600,
            color: muted,
          ),
        ),
        const SizedBox(height: 3),
        LayoutBuilder(
          builder: (context, constraints) {
            const dotSize = 8.0;
            final trackWidth = constraints.maxWidth;
            final dotLeft = ((trackWidth - dotSize) * fraction).clamp(
              0.0,
              (trackWidth - dotSize).clamp(0.0, double.infinity),
            );
            return SizedBox(
              height: dotSize + 2,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 3.5,
                    width: trackWidth,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.12,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Container(
                    height: 3.5,
                    width: (dotLeft + dotSize / 2).clamp(0.0, trackWidth),
                    decoration: BoxDecoration(
                      color: markerColor.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Positioned(
                    left: dotLeft,
                    child: Container(
                      width: dotSize,
                      height: dotSize,
                      decoration: BoxDecoration(
                        color: markerColor,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.surface,
                          width: 1.4,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 2.5),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Low ${NumberFormatter.bdFormat(low)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: context.textColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'High ${NumberFormatter.bdFormat(high)}',
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: context.textColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Live Buy vs Sell order-pressure horizontal split bar with explicit source label.
class _OrderPressureBar extends StatelessWidget {
  const _OrderPressureBar({
    required this.buyQty,
    required this.sellQty,
    required this.sourceLabel,
  });

  final int buyQty;
  final int sellQty;
  final String sourceLabel;

  @override
  Widget build(BuildContext context) {
    final total = buyQty + sellQty;
    if (total <= 0) return const SizedBox.shrink();
    final buyPct = (buyQty / total) * 100;
    final sellPct = 100 - buyPct;
    final buyFlex = (buyPct.round()).clamp(1, 99);
    final sellFlex = (100 - buyFlex).clamp(1, 99);
    final theme = Theme.of(context);
    final muted = QuoteUIHelper.labelColor(context);
    final buyColor = QuoteUIHelper.positiveColor(context);
    final sellColor = QuoteUIHelper.negativeColor(context);

    return Column(
      key: const Key('quote_order_pressure_bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Buyers ${buyPct.toStringAsFixed(0)}%',
                textAlign: TextAlign.start,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: buyColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                sourceLabel,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w500,
                  color: muted,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                'Sellers ${sellPct.toStringAsFixed(0)}%',
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: sellColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 5,
            child: Row(
              children: [
                Expanded(
                  flex: buyFlex,
                  child: Container(color: buyColor),
                ),
                const SizedBox(width: 1.5),
                Expanded(
                  flex: sellFlex,
                  child: Container(color: sellColor),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 5-segment horizontal stacked bar for Director / Govt / Institute / Foreign / Public.
class ShareholdingDistributionBar extends StatelessWidget {
  const ShareholdingDistributionBar({
    super.key,
    required this.director,
    required this.govt,
    required this.institute,
    required this.foreign,
    required this.public,
  });

  final double director;
  final double govt;
  final double institute;
  final double foreign;
  final double public;

  static const Color directorColor = Color(0xFF2563EB);
  static const Color govtColor = Color(0xFF0D9488);
  static const Color instituteColor = Color(0xFF7C3AED);
  static const Color foreignColor = Color(0xFFD97706);
  static const Color publicColor = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final segments = <(double, Color)>[
      (director, directorColor),
      (institute, instituteColor),
      (public, publicColor),
      (foreign, foreignColor),
      (govt, govtColor),
    ].where((s) => s.$1 > 0).toList();

    if (segments.isEmpty) return const SizedBox.shrink();

    return ClipRRect(
      key: const Key('shareholding_stacked_bar'),
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6.5,
        child: Row(
          children: [
            for (var i = 0; i < segments.length; i++) ...[
              if (i > 0) const SizedBox(width: 1.5),
              Expanded(
                flex: (segments[i].$1 * 100).round().clamp(1, 10000),
                child: Container(color: segments[i].$2),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCellData {
  const _StatCellData({
    required this.label,
    required this.value,
    this.valueColor,
    this.infoText,
    this.isLoading = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final String? infoText;
  final bool isLoading;
}

class _StatsGroupCard extends StatelessWidget {
  const _StatsGroupCard({
    required this.title,
    required this.columns,
    required this.items,
    this.footer,
    this.trailing,
  });

  final String title;
  final int columns;
  final List<_StatCellData> items;
  final Widget? footer;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final rowCount = items.isEmpty ? 0 : (items.length / columns).ceil();
    final dividerColor = context.dividerColor.withValues(alpha: 0.45);

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.42)
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          width: 0.8,
          color: context.borderSideColor.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 3,
                height: 10,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: QuoteUIHelper.labelColor(context),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          if (rowCount > 0) const SizedBox(height: 7),
          for (var r = 0; r < rowCount; r++) ...[
            if (r > 0) ...[
              const SizedBox(height: 6),
              Divider(height: 1, thickness: 0.6, color: dividerColor),
              const SizedBox(height: 6),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: 8),
                  Expanded(
                    child: (r * columns + c < items.length)
                        ? _StatCell(data: items[r * columns + c])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
          if (footer != null) ...[
            const SizedBox(height: 8),
            footer!,
          ],
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.data});

  final _StatCellData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = QuoteUIHelper.labelColor(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          data.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: muted,
          ),
        ),
        const SizedBox(height: 2.5),
        if (data.isLoading)
          Container(
            width: 38,
            height: 12,
            margin: const EdgeInsets.only(top: 2, bottom: 1),
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(3),
            ),
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  data.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
                    color: data.valueColor ?? context.textColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (data.infoText != null) ...[
                const SizedBox(width: 2),
                InfoTooltipIcon(
                  infoText: data.infoText!,
                  size: 13,
                  color: theme.colorScheme.primary,
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _CircuitLimitsBar extends StatelessWidget {
  const _CircuitLimitsBar({
    required this.circuitLow,
    required this.circuitUp,
  });

  final String circuitLow;
  final String circuitUp;

  @override
  Widget build(BuildContext context) {
    final lowColor = QuoteUIHelper.negativeColor(context);
    final upColor = QuoteUIHelper.positiveColor(context);
    return Row(
      children: [
        Expanded(
          child: _pill(
            context,
            icon: Icons.south_east_rounded,
            label: 'Circuit Low',
            value: circuitLow,
            accent: lowColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _pill(
            context,
            icon: Icons.north_east_rounded,
            label: 'Circuit High',
            value: circuitUp,
            accent: upColor,
          ),
        ),
      ],
    );
  }

  Widget _pill(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required Color accent,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          width: 0.7,
          color: accent.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 12.5, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: accent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
