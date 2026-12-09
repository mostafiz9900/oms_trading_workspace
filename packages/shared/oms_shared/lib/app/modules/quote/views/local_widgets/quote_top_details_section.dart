import '/app/global_widgets/responsive_wrap_widget.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/values/assets.dart';
import '../../../../core/values/colors.dart';
import '../../../../core/values/dimens.dart';
import '../../../../core/values/space.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import 'quote_pro_stats_cards.dart';
import 'quote_ui_helper.dart';
import '../../../watchlist/views/local_widgets/favourite_bottom_sheet.dart';

// ==========================================
// ==========================================
class QuoteTopDetailsSection extends StatelessWidget {
  final HomeController homeCon;
  const QuoteTopDetailsSection({super.key, required this.homeCon});

  @override
  Widget build(BuildContext context) {
    Divider dividerWidget = Divider(
      height: 0,
      thickness: 0.9,
      color: context.dividerColor,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSpace.spaceH10,
          _StockHeaderInfo(marketData: homeCon.marketData),
          AppSpace.spaceH8,
          _TimeAndSalesButton(homeCon: homeCon),
          AppSpace.spaceH8,
          _PriceAndFavSection(homeCon: homeCon),
          AppSpace.spaceH12,
          dividerWidget,
          AppSpace.spaceH2,

          _PerformanceMetricsWrap(marketData: homeCon.marketData),
          AppSpace.spaceH4,
          dividerWidget,
          AppSpace.spaceH8,

          _DetailedStatsWrap(homeCon: homeCon),
          AppSpace.spaceH10,
          dividerWidget,
          AppSpace.spaceH10,

          _DividendInfo(homeCon: homeCon),
          AppSpace.spaceH10,
          dividerWidget,
          AppSpace.spaceH10,

          _ShareholdingInfo(homeCon: homeCon),
          AppSpace.spaceH6,
        ],
      ),
    );
  }
}

// ==========================================
// ==========================================

/// কোম্পানির নাম, ক্যাটাগরি ব্যাজ এবং সেক্টর ইনফো
class _StockHeaderInfo extends StatelessWidget {
  final MarketModel marketData;
  const _StockHeaderInfo({required this.marketData});

  Color _categoryColor(String category) {
    switch (category.toUpperCase()) {
      case 'A':
        return const Color(0xFF16A34A);
      case 'B':
        return const Color(0xFF2563EB);
      case 'N':
        return const Color(0xFF7C3AED);
      case 'Z':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF64748B);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final category = marketData.shareType?.trim() ?? '';
    final sector = marketData.sector?.trim() ?? '';
    final catColor = _categoryColor(category);

    return RichText(
      text: TextSpan(
        text: marketData.fullName ?? '',
        style: textTheme.bodySmall?.copyWith(
          fontSize: AppDimens.space14,
          fontWeight: FontWeight.w600,
          color: context.textColor,
        ),
        children: [
          if (category.isNotEmpty)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: catColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: catColor.withValues(alpha: 0.35),
                    width: 0.7,
                  ),
                ),
                child: Text(
                  category,
                  style: textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: catColor,
                  ),
                ),
              ),
            ),
          if (sector.isNotEmpty)
            TextSpan(
              text: ' [$sector]',
              style: textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w400,
                fontSize: AppDimens.space12,
                color: context.textColor.withValues(alpha: 0.8),
              ),
            ),
        ],
      ),
    );
  }
}

/// Time and sales বাটন সেকশন
class _TimeAndSalesButton extends StatelessWidget {
  final HomeController homeCon;
  const _TimeAndSalesButton({required this.homeCon});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 33,
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.isDark ? ColorConstants.tapBgDark : Colors.grey[200],
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        onTap: () => homeCon.changeTabQuote(1),
        child: Row(
          children: [
            AppSpace.spaceW6,
            VisibleGetBuilder<HomeController>(
              id: 'timeAndSales',
              builder: (timeSalesCont) {
                if (timeSalesCont.shownMarket.timeAndSales.isNotEmpty) {
                  var firstItem = timeSalesCont.shownMarket.timeAndSales.first;
                  return Expanded(
                    child: Text(
                      'Traded ${firstItem.v ?? 0.0} shares @${firstItem.p ?? 0.0}Tk',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: AppDimens.space14,
                        fontWeight: FontWeight.w600,
                        color: context.textColor,
                      ),
                    ),
                  );
                } else {
                  return Expanded(
                    child: Text(
                      'No data available',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: AppDimens.space14,
                        fontWeight: FontWeight.w600,
                        color: context.textColor,
                      ),
                    ),
                  );
                }
              },
            ),
            Row(
              children: [
                Text(
                  'List ',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: AppDimens.space14,
                    fontWeight: FontWeight.w600,
                    color: context.buttonColor,
                  ),
                ),
                SvgPicture.asset(
                  AssetsConstants.goFow,
                  colorFilter: ColorFilter.mode(
                    context.buttonColor,
                    BlendMode.srcIn,
                  ),
                ),
              ],
            ),
            AppSpace.spaceW12,
          ],
        ),
      ),
    );
  }
}

/// প্রাইস, এভারেজ, লেআউট টগল এবং ফেভারিট বাটন
class _PriceAndFavSection extends StatelessWidget {
  final HomeController homeCon;
  const _PriceAndFavSection({required this.homeCon});

  @override
  Widget build(BuildContext context) {
    var favList = homeCon.isFav(homeCon.marketData.orderBook ?? 0);
    final updatePriceWithColor = NumberHelper.formatPriceChange(
      (homeCon.marketData.activePrice) - (homeCon.marketData.reference ?? 0.0),
      context,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: RichText(
            text: TextSpan(
              text: homeCon.marketData.activePrice.toStringAsFixed(1),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: AppDimens.space14,
                fontWeight: FontWeight.w600,
                color: context.textColor,
              ),
              children: [
                TextSpan(
                  text:
                      ' ${updatePriceWithColor.text} (${homeCon.marketData.d?.toStringAsFixed(2) ?? "0.00"}%)',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: AppDimens.space14,
                    color: updatePriceWithColor.color,
                  ),
                ),
                TextSpan(
                  text:
                      ' Avg: ${homeCon.marketData.vwap?.toStringAsFixed(2) ?? 0.0}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: AppDimens.space14,
                    color: context.textColor,
                  ),
                ),
              ],
            ),
          ),
        ),
        _buildFavButtons(context, favList),
      ],
    );
  }

  Widget _buildFavButtons(BuildContext context, bool favList) {
    final theme = Theme.of(context);
    return Row(
      children: [
        // Alarm icon temporarily commented out — replaced with Detailed Stats UI layout toggle.
        // Container(
        //   height: 28,
        //   width: 45,
        //   padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
        //   decoration: BoxDecoration(
        //     color: context.bgColor,
        //     borderRadius: BorderRadius.circular(8),
        //     border: Border.all(color: ColorConstants.redColor, width: 1),
        //   ),
        //   child: SvgPicture.asset(AssetsConstants.timeSvg, width: 30),
        // ),
        VisibleGetBuilder<HomeController>(
          id: QuoteMixin.detailedStatsViewUpdateId,
          builder: (statsCon) {
            final isCardView = statsCon.isDetailedStatsCardView;
            final activeColor = theme.colorScheme.primary;
            return Tooltip(
              message: isCardView
                  ? 'Switch to classic view'
                  : 'Switch to card view',
              child: InkWell(
                key: const Key('quote_stats_layout_toggle'),
                borderRadius: BorderRadius.circular(8),
                onTap: statsCon.toggleDetailedStatsView,
                child: Container(
                  height: 28,
                  width: 45,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isCardView
                        ? activeColor.withValues(alpha: 0.12)
                        : context.bgColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isCardView
                          ? activeColor
                          : context.borderSideColor,
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    isCardView
                        ? Icons.grid_view_rounded
                        : Icons.dashboard_outlined,
                    size: 18,
                    color: isCardView ? activeColor : context.textColor,
                  ),
                ),
              ),
            );
          },
        ),
        AppSpace.spaceW4,
        InkWell(
          onTap: () {
            if (!favList) {
              favouriteBottomSheet(context, homeCon.marketData);
            }
          },
          child: Container(
            height: 28,
            width: 45,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            decoration: BoxDecoration(
              color: context.bgColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: context.borderSideColor, width: 1),
            ),
            child: favList
                ? const Icon(Icons.favorite, color: Colors.red, size: 22)
                : SvgPicture.asset(
                    AssetsConstants.loveSvg,
                    colorFilter: ColorFilter.mode(
                      ColorConstants.buttonColorDark,
                      BlendMode.srcIn,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// 1w, 1m, 1y ইত্যাদি পারফরম্যান্স
class _PerformanceMetricsWrap extends StatelessWidget {
  final MarketModel marketData;
  const _PerformanceMetricsWrap({required this.marketData});

  @override
  Widget build(BuildContext context) {
    return ResponsiveWrap(
      minItemWidth: 50,
      children: [
        QuoteUIHelper.buildSingleItem(
          context,
          'Today',
          '${NumberHelper.formatSigned(marketData.d)}%',
          NumberHelper.getColor(marketData.d),
        ),
        QuoteUIHelper.buildSingleItem(
          context,
          '1 wk',
          '${NumberHelper.formatSigned(marketData.chp1w)}%',
          NumberHelper.getColor(marketData.chp1w),
        ),
        QuoteUIHelper.buildSingleItem(
          context,
          '2 wk',
          '${NumberHelper.formatSigned(marketData.chp2w)}%',
          NumberHelper.getColor(marketData.chp2w),
        ),
        QuoteUIHelper.buildSingleItem(
          context,
          '1 mths',
          '${NumberHelper.formatSigned(marketData.chp1m)}%',
          NumberHelper.getColor(marketData.chp1m),
        ),
        QuoteUIHelper.buildSingleItem(
          context,
          '6 mths',
          '${NumberHelper.formatSigned(marketData.chp6m)}%',
          NumberHelper.getColor(marketData.chp6m),
        ),
        QuoteUIHelper.buildSingleItem(
          context,
          '1 yr',
          '${NumberHelper.formatSigned(marketData.chp1y)}%',
          NumberHelper.getColor(marketData.chp1y),
        ),
      ],
    );
  }
}

/// Switches between the responsive classic stats wrap (default) and the
/// pro-level grouped cards view via the header layout toggle button.
class _DetailedStatsWrap extends StatelessWidget {
  final HomeController homeCon;
  const _DetailedStatsWrap({required this.homeCon});

  @override
  Widget build(BuildContext context) {
    return VisibleGetBuilder<HomeController>(
      id: QuoteMixin.detailedStatsViewUpdateId,
      builder: (statsCon) {
        if (statsCon.isDetailedStatsCardView) {
          return QuoteProStatsCards(homeCon: statsCon);
        }
        return _ClassicDetailedStatsWrap(homeCon: statsCon);
      },
    );
  }
}

/// Classic compact Open, High, Low, EPS, NOCFPS wrap — responsive across all
/// screen sizes (2 cols @ 320px 1.5x, 3 cols @ 320px, 4 cols @ 360-430px,
/// capped at 6 cols on tablets) with accurate fundamentals & units.
class _ClassicDetailedStatsWrap extends StatelessWidget {
  final HomeController homeCon;
  const _ClassicDetailedStatsWrap({required this.homeCon});

  /// Classic view keeps values calm & neutral like StockNow's compact grid,
  /// highlighting only negative earnings/cash-flow as a risk cue.
  Color? _negativeOnlyColor(
    BuildContext context,
    double? value, {
    required bool isLoading,
  }) {
    if (isLoading || value == null || !value.isFinite) return null;
    if (value < 0) return QuoteUIHelper.negativeColor(context);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final mData = homeCon.marketData;
    final cData = homeCon.company;
    final f = cData?.fundamentals;
    final bool isLoadingCompany = homeCon.isCompanyLoading && cData == null;
    final epsTtm = QuoteFundamentalsFormat.effectiveEpsTtm(f);
    final divTooltip = isLoadingCompany
        ? null
        : QuoteFundamentalsFormat.dividendTooltip(f);
    String fundamentalVal(String value) => isLoadingCompany ? '...' : value;

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final responsiveMinWidth = (82.0 * textScale.clamp(1.0, 1.5)).clamp(
      82.0,
      120.0,
    );

    return BetterResponsiveWrap(
      minItemWidth: responsiveMinWidth,
      maxColumns: 6,
      spacing: 8,
      runSpacing: 10,
      children: [
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Open',
          NumberFormatter.bdFormat(mData.open ?? 0.0),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'High',
          NumberFormatter.bdFormat(mData.high ?? 0.0),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Low',
          NumberFormatter.bdFormat(mData.low ?? 0.0),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItemWithTooltip(
          context,
          'YCP',
          NumberFormatter.bdFormat(mData.reference ?? 0.0),
          width: null,
          formatAsCrore: false,
          showInfo: true,
          infoText: "Yesterday's Closing Price (Previous Close)",
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Vol',
          NumberFormatter.bdFormat(mData.volume ?? 0.0, decimalPlaces: 0),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          '52W High',
          NumberFormatter.bdFormat('${mData.wk52High ?? 0.0}'),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          '52W Low',
          NumberFormatter.bdFormat('${mData.wk52Low ?? 0.0}'),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Circuit Low',
          NumberFormatter.bdFormat(mData.dl ?? 0.0),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Circuit High',
          NumberFormatter.bdFormat(mData.dh ?? 0.0),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Value',
          NumberFormatter.smartMarketFormat(mData.val ?? 0),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItemWithTooltip(
          context,
          'P/E (TTM)',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.peTtm)),
          width: null,
          formatAsCrore: false,
          showInfo: true,
          infoText: isLoadingCompany
              ? 'Loading fundamentals...'
              : 'TTM P/E: ${QuoteFundamentalsFormat.formatFixed(f?.peTtm)}'
                    '${f?.peAudited != null ? '\nAudited P/E: ${f!.peAudited!.toStringAsFixed(2)}' : ''}',
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS (TTM)',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(epsTtm)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            epsTtm,
            isLoading: isLoadingCompany,
          ),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NAV',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.nav)),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItemWithTooltip(
          context,
          'Total Share',
          fundamentalVal(
            QuoteFundamentalsFormat.formatCroreOrDash(f?.ttlShare),
          ),
          width: null,
          formatAsCrore: false,
          showInfo: true,
          infoText: isLoadingCompany
              ? 'Loading fundamentals...'
              : 'Total no of Share : ${QuoteFundamentalsFormat.formatCroreOrDash(f?.ttlShare)}',
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Trades',
          NumberFormatter.bdFormat(mData.trades ?? 0, decimalPlaces: 0),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Yr End',
          fundamentalVal(f?.yrEnd?.isNotEmpty == true ? f!.yrEnd! : '--'),
          width: null,
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS Ann${QuoteFundamentalsFormat.shortYear(f?.eps?.annYear)}',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.eps?.ann)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            f?.eps?.ann,
            isLoading: isLoadingCompany,
          ),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS Q1${QuoteFundamentalsFormat.shortYear(f?.eps?.q1Year)}',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.eps?.q1)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            f?.eps?.q1,
            isLoading: isLoadingCompany,
          ),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS Q2${QuoteFundamentalsFormat.shortYear(f?.eps?.q2Year)}',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.eps?.q2)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            f?.eps?.q2,
            isLoading: isLoadingCompany,
          ),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS Q3${QuoteFundamentalsFormat.shortYear(f?.eps?.q3Year)}',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.eps?.q3)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            f?.eps?.q3,
            isLoading: isLoadingCompany,
          ),
        ),
        if (divTooltip != null)
          QuoteUIHelper.buildPerformanceItemWithTooltip(
            context,
            'Div${QuoteFundamentalsFormat.shortYear(f?.divYear)}',
            fundamentalVal(QuoteFundamentalsFormat.formatDividend(f)),
            width: null,
            formatAsCrore: false,
            showInfo: true,
            infoText: divTooltip,
          )
        else
          QuoteUIHelper.buildPerformanceItem(
            context,
            'Div${QuoteFundamentalsFormat.shortYear(f?.divYear)}',
            fundamentalVal(QuoteFundamentalsFormat.formatDividend(f)),
            width: null,
          ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NOCFPS Ann${QuoteFundamentalsFormat.shortYear(f?.nocfps?.annYear)}',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.nocfps?.ann)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            f?.nocfps?.ann,
            isLoading: isLoadingCompany,
          ),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NOCFPS Q1${QuoteFundamentalsFormat.shortYear(f?.nocfps?.q1Year)}',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.nocfps?.q1)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            f?.nocfps?.q1,
            isLoading: isLoadingCompany,
          ),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NOCFPS Q2${QuoteFundamentalsFormat.shortYear(f?.nocfps?.q2Year)}',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.nocfps?.q2)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            f?.nocfps?.q2,
            isLoading: isLoadingCompany,
          ),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NOCFPS Q3${QuoteFundamentalsFormat.shortYear(f?.nocfps?.q3Year)}',
          fundamentalVal(QuoteFundamentalsFormat.formatFixed(f?.nocfps?.q3)),
          width: null,
          valueColor: _negativeOnlyColor(
            context,
            f?.nocfps?.q3,
            isLoading: isLoadingCompany,
          ),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Div Yield${QuoteFundamentalsFormat.shortYear(f?.divYear)}',
          fundamentalVal(QuoteFundamentalsFormat.formatPercent(f?.divYield)),
          width: null,
        ),
      ],
    );
  }
}

/// ডিভিডেন্ড ও রেকর্ড ডেট
class _DividendInfo extends StatelessWidget {
  final HomeController homeCon;
  const _DividendInfo({required this.homeCon});

  @override
  Widget build(BuildContext context) {
    final bool isLoadingCompany =
        homeCon.isCompanyLoading && homeCon.company == null;
    final fundamentals = homeCon.company?.fundamentals;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: _buildDateText(
            context,
            "Last AGM:",
            isLoadingCompany ? '...' : (fundamentals?.lastAgm ?? 'N/A'),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: _buildDateText(
            context,
            "Record date:",
            isLoadingCompany ? '...' : (fundamentals?.recordDate ?? 'N/A'),
          ),
        ),
      ],
    );
  }

  Widget _buildDateText(BuildContext context, String label, String value) {
    final textTheme = Theme.of(context).textTheme;
    return RichText(
      text: TextSpan(
        text: label,
        style: textTheme.bodySmall?.copyWith(
          fontSize: AppDimens.space14,
          fontWeight: FontWeight.w600,
          color: HexColor('#9C9FA4'),
        ),
        children: [
          TextSpan(
            text: ' $value',
            style: textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: AppDimens.space14,
              color: context.textColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// শেয়ারহোল্ডিং সেকশন (with 5-segment stacked distribution bar)
class _ShareholdingInfo extends StatelessWidget {
  final HomeController homeCon;
  const _ShareholdingInfo({required this.homeCon});

  @override
  Widget build(BuildContext context) {
    final sData = homeCon.company?.shareHolding;
    final bool isLoadingCompany =
        homeCon.isCompanyLoading && homeCon.company == null;
    String pct(double? value) =>
        isLoadingCompany ? '...' : '${NumberFormatter.bdFormat(value ?? 0.0)}%';
    String shares(double? value) =>
        isLoadingCompany || value == null ? '' : '${value}cr';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                'Share Holding as on (${isLoadingCompany ? '...' : (sData?.asOnDate ?? 'N/A')})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: HexColor('#A8A8AA'),
                ),
              ),
            ),
            if (isLoadingCompany) ...[
              const SizedBox(width: 8),
              const SizedBox(
                key: Key('company_fundamentals_loader'),
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              ),
            ],
          ],
        ),
        if (!isLoadingCompany && sData != null) ...[
          AppSpace.spaceH8,
          ShareholdingDistributionBar(
            director: sData.director ?? 0,
            govt: sData.govt ?? 0,
            institute: sData.institute ?? 0,
            foreign: sData.foreign ?? 0,
            public: sData.public ?? 0,
          ),
        ],
        AppSpace.spaceH10,
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            QuoteUIHelper.build4Item(
              context,
              'Director:',
              pct(sData?.director),
              shares(sData?.sharesCr?.director),
              dotColor: ShareholdingDistributionBar.directorColor,
            ),
            QuoteUIHelper.build4Item(
              context,
              'Govt:',
              pct(sData?.govt),
              shares(sData?.sharesCr?.govt),
              dotColor: ShareholdingDistributionBar.govtColor,
            ),
            QuoteUIHelper.build4Item(
              context,
              'Institute:',
              pct(sData?.institute),
              shares(sData?.sharesCr?.institute),
              dotColor: ShareholdingDistributionBar.instituteColor,
            ),
            QuoteUIHelper.build4Item(
              context,
              'Foreign:',
              pct(sData?.foreign),
              shares(sData?.sharesCr?.foreign),
              dotColor: ShareholdingDistributionBar.foreignColor,
            ),
            QuoteUIHelper.build4Item(
              context,
              'Public:',
              pct(sData?.public),
              shares(sData?.sharesCr?.public),
              dotColor: ShareholdingDistributionBar.publicColor,
            ),
          ],
        ),
      ],
    );
  }
}
