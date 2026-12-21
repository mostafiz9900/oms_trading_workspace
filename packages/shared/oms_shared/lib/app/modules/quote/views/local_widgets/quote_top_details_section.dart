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
    final mData = homeCon.marketData;
    final updatePriceWithColor = NumberHelper.formatPriceChange(
      mData.activePrice - (mData.reference ?? 0.0),
      context,
    );
    final pctText = mData.percentageChange.toStringAsFixed(2);
    final avgText = NumberFormatter.bdFormat(mData.vwap ?? 0.0);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: RichText(
            text: TextSpan(
              text: NumberFormatter.bdFormat(mData.activePrice),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: AppDimens.space14,
                fontWeight: FontWeight.w600,
                color: context.textColor,
              ),
              children: [
                TextSpan(
                  text: ' ${updatePriceWithColor.text} ($pctText%)',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: AppDimens.space14,
                    color: updatePriceWithColor.color,
                  ),
                ),
                TextSpan(
                  text: ' Avg: $avgText',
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
        _buildFavButtons(context),
      ],
    );
  }

  Widget _buildFavButtons(BuildContext context) {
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
        VisibleGetBuilder<HomeController>(
          id: 'fav_status',
          builder: (favCon) {
            final isFavorite = favCon.isFav(favCon.marketData.orderBook ?? 0);
            return Tooltip(
              message: isFavorite ? 'Saved in Watchlist' : 'Add to Watchlist',
              child: InkWell(
                key: const Key('quote_fav_button'),
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  if (!isFavorite) {
                    favouriteBottomSheet(context, favCon.marketData);
                  }
                },
                child: Container(
                  height: 28,
                  width: 45,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isFavorite
                        ? const Color(0xFFEF4444).withValues(alpha: 0.10)
                        : context.bgColor,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isFavorite
                          ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                          : context.borderSideColor,
                      width: 1,
                    ),
                  ),
                  child: isFavorite
                      ? const Icon(Icons.favorite, color: Colors.red, size: 20)
                      : SvgPicture.asset(
                          AssetsConstants.loveSvg,
                          colorFilter: ColorFilter.mode(
                            ColorConstants.buttonColorDark,
                            BlendMode.srcIn,
                          ),
                        ),
                ),
              ),
            );
          },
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

/// Classic compact Open, High, Low wrap — scaled around 5 columns on standard
/// phones (3 cols @ 320px 1.5x, 4 cols @ 320–358px, 5 cols @ 360–427px,
/// 6 cols @ 428–496px, 7 cols @ landscape/foldable, capped at 8 cols on tablets)
/// plus the shared collapsible EPS & Cash Flow table below.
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
    final responsiveMinWidth = (63.0 * textScale.clamp(1.0, 1.5)).clamp(
      63.0,
      96.0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        BetterResponsiveWrap(
          minItemWidth: responsiveMinWidth,
          maxColumns: 8,
          spacing: 6,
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
              'Div Yield${QuoteFundamentalsFormat.shortYear(f?.divYear)}',
              fundamentalVal(QuoteFundamentalsFormat.formatPercent(f?.divYield)),
              width: null,
            ),
          ],
        ),
        const SizedBox(height: 10),
        QuoteEpsCashFlowCard(fundamentals: f, isLoading: isLoadingCompany),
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

/// Pro Shareholding Pattern card displaying all `share_holding` fields:
/// formatted `as_on_date`, 5-segment stacked bar, per-holder percentage,
/// `shares_cr`, exact `shares_count`, monthly `changes` pill, and total shares.
class _ShareholdingInfo extends StatelessWidget {
  final HomeController homeCon;
  const _ShareholdingInfo({required this.homeCon});

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _formatAsOnDate(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return 'N/A';
    final dt = DateTime.tryParse(trimmed);
    if (dt == null) return trimmed;
    return '${dt.day.toString().padLeft(2, '0')} ${_months[dt.month - 1]} ${dt.year}';
  }

  String? _shareSubtitle({double? sharesCr, double? sharesCount}) {
    final hasCount =
        sharesCount != null && sharesCount.isFinite && sharesCount > 0;
    final hasCr = sharesCr != null && sharesCr.isFinite && sharesCr > 0;
    if (hasCr && hasCount) {
      return '${sharesCr.toStringAsFixed(2)} Cr · '
          '${NumberFormatter.bdFormat(sharesCount.round(), decimalPlaces: 0)} shares';
    }
    if (hasCount) {
      return '${NumberFormatter.smartMarketFormat(sharesCount)} · '
          '${NumberFormatter.bdFormat(sharesCount.round(), decimalPlaces: 0)} shares';
    }
    if (hasCr) {
      return '${sharesCr.toStringAsFixed(2)} Cr shares';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sData = homeCon.company?.shareHolding;
    final ttlShare = homeCon.company?.fundamentals?.ttlShare;
    final bool isLoadingCompany =
        homeCon.isCompanyLoading && homeCon.company == null;
    final labelColor = QuoteUIHelper.labelColor(context);
    final dividerColor = context.dividerColor.withValues(alpha: 0.45);

    final holders =
        <
          ({
            String name,
            Color color,
            double pct,
            double? sharesCr,
            double? sharesCount,
            double? change,
          })
        >[
          (
            name: 'Sponsor / Director',
            color: ShareholdingDistributionBar.directorColor,
            pct: sData?.director ?? 0.0,
            sharesCr: sData?.sharesCr?.director,
            sharesCount: sData?.sharesCount?.director,
            change: sData?.changes?.director,
          ),
          (
            name: 'Institute',
            color: ShareholdingDistributionBar.instituteColor,
            pct: sData?.institute ?? 0.0,
            sharesCr: sData?.sharesCr?.institute,
            sharesCount: sData?.sharesCount?.institute,
            change: sData?.changes?.institute,
          ),
          (
            name: 'Public',
            color: ShareholdingDistributionBar.publicColor,
            pct: sData?.public ?? 0.0,
            sharesCr: sData?.sharesCr?.public,
            sharesCount: sData?.sharesCount?.public,
            change: sData?.changes?.public,
          ),
          (
            name: 'Foreign',
            color: ShareholdingDistributionBar.foreignColor,
            pct: sData?.foreign ?? 0.0,
            sharesCr: sData?.sharesCr?.foreign,
            sharesCount: sData?.sharesCount?.foreign,
            change: sData?.changes?.foreign,
          ),
          (
            name: 'Govt',
            color: ShareholdingDistributionBar.govtColor,
            pct: sData?.govt ?? 0.0,
            sharesCr: sData?.sharesCr?.govt,
            sharesCount: sData?.sharesCount?.govt,
            change: sData?.changes?.govt,
          ),
        ];

    final double countSum = holders.fold<double>(
      0.0,
      (sum, h) => sum + ((h.sharesCount ?? 0) > 0 ? h.sharesCount! : 0.0),
    );
    final double totalShares = countSum > 0 ? countSum : (ttlShare ?? 0.0);

    return Container(
      key: const Key('shareholding_pattern_card'),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Header: Title + As-on Date Pill ────────────────────────────────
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
                  'SHAREHOLDING PATTERN',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: labelColor,
                  ),
                ),
              ),
              if (isLoadingCompany)
                const SizedBox(
                  key: Key('company_fundamentals_loader'),
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.8),
                )
              else ...[
                const SizedBox(width: 6),
                Flexible(
                  flex: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: labelColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      _formatAsOnDate(sData?.asOnDate),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.8,
                        fontWeight: FontWeight.w600,
                        color: labelColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),

          if (!isLoadingCompany && sData != null) ...[
            const SizedBox(height: 8),
            ShareholdingDistributionBar(
              director: sData.director ?? 0,
              govt: sData.govt ?? 0,
              institute: sData.institute ?? 0,
              foreign: sData.foreign ?? 0,
              public: sData.public ?? 0,
            ),
          ],

          const SizedBox(height: 8),

          // ── Holder Rows ────────────────────────────────────────────────────
          for (var i = 0; i < holders.length; i++) ...[
            if (i > 0) Divider(height: 9, thickness: 0.5, color: dividerColor),
            _ShareholderRow(
              name: holders[i].name,
              dotColor: holders[i].color,
              percentage: holders[i].pct,
              subtitle: isLoadingCompany
                  ? null
                  : _shareSubtitle(
                      sharesCr: holders[i].sharesCr,
                      sharesCount: holders[i].sharesCount,
                    ),
              change: isLoadingCompany ? null : holders[i].change,
              isLoading: isLoadingCompany,
            ),
          ],

          // ── Total Shares Footer ────────────────────────────────────────────
          if (!isLoadingCompany && totalShares > 0) ...[
            const SizedBox(height: 7),
            Divider(height: 1, thickness: 0.6, color: dividerColor),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'Total Shares',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: labelColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${NumberFormatter.bdFormat(totalShares.round(), decimalPlaces: 0)} '
                    '(${NumberFormatter.smartMarketFormat(totalShares)})',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: context.textColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ShareholderRow extends StatelessWidget {
  const _ShareholderRow({
    required this.name,
    required this.dotColor,
    required this.percentage,
    required this.subtitle,
    required this.change,
    required this.isLoading,
  });

  final String name;
  final Color dotColor;
  final double percentage;
  final String? subtitle;
  final double? change;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelColor = QuoteUIHelper.labelColor(context);
    final hasChange = change != null && change!.isFinite && change != 0;
    final isInactive =
        !isLoading && percentage <= 0 && subtitle == null && !hasChange;

    final Color nameColor = isInactive
        ? labelColor
        : context.textColor;
    final Color pctColor = isInactive
        ? labelColor
        : context.textColor;

    final Color? changeColor = hasChange
        ? (change! > 0
              ? QuoteUIHelper.positiveColor(context)
              : QuoteUIHelper.negativeColor(context))
        : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isInactive
                          ? dotColor.withValues(alpha: 0.4)
                          : dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: isInactive
                            ? FontWeight.w500
                            : FontWeight.w600,
                        color: nameColor,
                        height: 1.15,
                      ),
                    ),
                  ),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 1.5),
                Padding(
                  padding: const EdgeInsets.only(left: 13),
                  child: Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.8,
                      fontWeight: FontWeight.w500,
                      color: labelColor,
                      height: 1.15,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (isLoading)
          Container(
            width: 40,
            height: 11,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(3),
            ),
          )
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${NumberFormatter.bdFormat(percentage)}%',
                maxLines: 1,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.8,
                  fontWeight: isInactive ? FontWeight.w500 : FontWeight.w700,
                  color: pctColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (hasChange) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4.5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: changeColor!.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${change! > 0 ? '▲' : '▼'}${change!.abs().toStringAsFixed(2)}%',
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: changeColor,
                      height: 1.15,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}
