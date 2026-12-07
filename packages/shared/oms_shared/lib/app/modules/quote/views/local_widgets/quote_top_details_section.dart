import '/app/global_widgets/responsive_wrap_widget.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:getxify/getxify.dart';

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

/// কোম্পানির নাম এবং সেক্টর ইনফো
class _StockHeaderInfo extends StatelessWidget {
  final MarketModel marketData;
  const _StockHeaderInfo({required this.marketData});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        text: marketData.fullName ?? "",
        style: Get.context!.textTheme.bodySmall?.copyWith(
          fontSize: AppDimens.space14,
          fontWeight: FontWeight.w600,
          color: context.textColor,
        ),
        children: [
          TextSpan(
            text: ' [${marketData.shareType ?? ""}]',
            style: Get.context!.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w400,
              fontSize: AppDimens.space12,
              color: context.textColor,
            ),
          ),
          TextSpan(
            text: ' [${marketData.sector ?? ""}]',
            style: Get.context!.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w400,
              fontSize: AppDimens.space12,
              color: context.textColor,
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
      width: Get.context!.width,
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
                      style: Get.context!.textTheme.bodySmall?.copyWith(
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
                      style: Get.context!.textTheme.bodySmall?.copyWith(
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
                  style: Get.context!.textTheme.bodySmall?.copyWith(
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

/// প্রাইস, এভারেজ এবং ফেভারিট বাটন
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
              style: Get.context!.textTheme.bodySmall?.copyWith(
                fontSize: AppDimens.space14,
                fontWeight: FontWeight.w600,
                color: context.textColor,
              ),
              children: [
                TextSpan(
                  text:
                      ' ${updatePriceWithColor.text} (${homeCon.marketData.d?.toStringAsFixed(2) ?? "0.00"}%)',
                  style: Get.context!.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: AppDimens.space14,
                    color: updatePriceWithColor.color,
                  ),
                ),
                TextSpan(
                  text:
                      ' Avg: ${homeCon.marketData.vwap?.toStringAsFixed(2) ?? 0.0}',
                  style: Get.context!.textTheme.bodySmall?.copyWith(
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
    return Row(
      children: [
        Container(
          height: 28,
          width: 45,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          decoration: BoxDecoration(
            color: context.bgColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: ColorConstants.redColor, width: 1),
          ),
          child: SvgPicture.asset(AssetsConstants.timeSvg, width: 30),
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

/// Open, High, Low ইত্যাদি ডিটেইলড স্ট্যাটস
class _DetailedStatsWrap extends StatelessWidget {
  final HomeController homeCon;
  const _DetailedStatsWrap({required this.homeCon});

  @override
  Widget build(BuildContext context) {
    final mData = homeCon.marketData;
    final cData = homeCon.company;
    final bool isLoadingCompany = homeCon.isCompanyLoading && cData == null;
    final double epsQ1 = cData?.fundamentals?.eps?.q1 ?? 0.0;
    final double epsQ2 = cData?.fundamentals?.eps?.q2 ?? 0.0;
    final double epsQ3 = cData?.fundamentals?.eps?.q3 ?? 0.0;
    final double epsAnn = cData?.fundamentals?.eps?.ann ?? 0.0;
    final double divident = cData?.fundamentals?.dividend ?? 0.0;
    final double divYield = cData?.fundamentals?.divYield ?? 0.0;
    final double annNocfps = cData?.fundamentals?.nocfps?.ann ?? 0.0;
    final double q2Nocfps = cData?.fundamentals?.nocfps?.q2 ?? 0.0;
    final double q3Nocfps = cData?.fundamentals?.nocfps?.q3 ?? 0.0;
    final double epsTTM = epsQ1 + epsQ2 + epsQ3 + epsAnn;
    final double peTtm = cData?.fundamentals?.peTtm ?? 0.0;
    final funcamental = cData?.fundamentals;
    String fundamentalVal(String value) => isLoadingCompany ? '...' : value;

    return BetterResponsiveWrap(
      minItemWidth: 60,
      children: [
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Open:',
          NumberFormatter.bdFormat(mData.open ?? 0.0, decimalPlaces: 1),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'High:',
          NumberFormatter.bdFormat(mData.high ?? 0.0),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Low:',
          NumberFormatter.bdFormat(mData.low ?? 0.0),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'YCP:',
          NumberFormatter.bdFormat(mData.reference ?? 0.0),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Vol:',
          NumberFormatter.bdFormat(mData.volume ?? 0.0, decimalPlaces: 0),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          '52W H:',
          NumberFormatter.bdFormat("${mData.wk52High ?? 0.0}"),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          '52W L:',
          NumberFormatter.bdFormat("${mData.wk52Low ?? 0.0}"),
        ),

        QuoteUIHelper.buildPerformanceItem(
          context,
          'Crct Lw:',
          NumberFormatter.bdFormat(mData.dl ?? 0.0),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Circuit Up:',
          '${mData.dh ?? '0'}',
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Value:',
          NumberFormatter.croreFormat("${mData.val}"),
        ),

        QuoteUIHelper.buildPerformanceItemWithTooltip(
          context,
          'P/E(TTM):',
          fundamentalVal(peTtm.toStringAsFixed(2)),
          showInfo: true,
          infoText: isLoadingCompany
              ? 'Loading fundamentals...'
              : 'Unaudited P/E : ${NumberFormatter.bdFormat(peTtm)}',
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS (TTM)',
          fundamentalVal(
            epsTTM.toStringAsFixed(2),
          ), // দশমিকের পর ২ ঘর পর্যন্ত দেখানোর জন্য
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NAV:',
          fundamentalVal('${cData?.fundamentals?.nav ?? 0.0}'),
        ),
        QuoteUIHelper.buildPerformanceItemWithTooltip(
          context,
          'Ttl Share:',
          // '${cData?.shareholding?.totalSharesMillions ?? 0.0}',
          fundamentalVal('${cData?.fundamentals?.ttlShare ?? 0}'),
          showInfo: true,
          infoText: isLoadingCompany
              ? 'Loading fundamentals...'
              : 'Total no of Share : ${NumberFormatter.croreFormat("${cData?.fundamentals?.ttlShare}")}',
        ),
        // QuoteUIHelper.buildPerformanceItem(
        //   context,
        //   'Trade:',
        //   NumberFormatter.bdFormatInt(mData.trades?.toInt() ?? 0),
        // ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Yr end:',
          fundamentalVal(cData?.fundamentals?.yrEnd ?? ""),
        ),

        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS Ann-${funcamental?.eps?.annYear ?? ""}',
          fundamentalVal(epsAnn.toStringAsFixed(2)),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS Q1-${funcamental?.eps?.q1Year ?? ""}',
          fundamentalVal(epsQ1.toStringAsFixed(2)),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS Q2-${funcamental?.eps?.q2Year ?? ""}',
          fundamentalVal(epsQ2.toStringAsFixed(2)),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'EPS Q3-${funcamental?.eps?.q3Year ?? ""}',
          fundamentalVal(epsQ3.toStringAsFixed(2)),
        ),

        QuoteUIHelper.buildPerformanceItem(
          context,
          'Div-${funcamental?.divYear ?? ""}',
          fundamentalVal('$divident% csh'),
        ),

        QuoteUIHelper.buildPerformanceItem(
          context,
          'NOCFPS Ann-${funcamental?.nocfps?.annYear ?? ""}',
          fundamentalVal('$annNocfps% csh'),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NOCFPS Q1-2024',
          fundamentalVal('0% csh'),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NOCFPS Q2-6mnth',
          fundamentalVal('$q2Nocfps% csh'),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'NOCFPS Q3-9mnth',
          fundamentalVal('${q3Nocfps.toStringAsFixed(2)}% csh'),
        ),
        QuoteUIHelper.buildPerformanceItem(
          context,
          'Div Yield ${funcamental?.nocfps?.annYear ?? ""}',
          fundamentalVal('${divYield.toStringAsFixed(2)}% csh'),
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

/// শেয়ারহোল্ডিং সেকশন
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
            Text(
              'Share Holding as on (${isLoadingCompany ? '...' : (sData?.asOnDate ?? 'N/A')})',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: HexColor('#A8A8AA'),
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
            ),
            QuoteUIHelper.build4Item(
              context,
              'Govt:',
              pct(sData?.govt),
              shares(sData?.sharesCr?.govt),
            ),
            QuoteUIHelper.build4Item(
              context,
              'Institute:',
              pct(sData?.institute),
              shares(sData?.sharesCr?.institute),
            ),
            QuoteUIHelper.build4Item(
              context,
              'Foreign:',
              pct(sData?.foreign),
              shares(sData?.sharesCr?.foreign),
            ),
            QuoteUIHelper.build4Item(
              context,
              'Public:',
              pct(sData?.public),
              shares(sData?.sharesCr?.public),
            ),
          ],
        ),
      ],
    );
  }
}
