import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../../global_widgets/empty_widget.dart';
import '../../../../global_widgets/appbar_right_search_tap.dart';
import '../../../../global_widgets/exchange/exchange_switcher.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../global_widgets/responsive_wrap_widget.dart';
import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/values/dimens.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../global_widgets/common_market_logic.dart';
import '../../../../global_widgets/custom_app_bar.dart';
import '../../../../global_widgets/shared_market_components.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';

// ========================================================
// ========================================================
class ProSectorHorizontalList extends StatelessWidget {
  const ProSectorHorizontalList({super.key});

  @override
  Widget build(BuildContext context) {
    return VisibleGetBuilder<HomeController>(
      id: 'sectorSummary',
      builder: (homeCon) {
        final sectorList = homeCon.marketOverviewFeed.sectorSummaryList;

        if (sectorList.isEmpty) return const SizedBox.shrink();

        return SizedBox(
          height: 85,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),

            itemCount: sectorList.length,
            itemBuilder: (context, index) {
              final sector = sectorList[index];
              final bool isPositive = sector.avgTodayChange >= 0;

              final changeColor = isPositive
                  ? Colors.green.shade700
                  : Colors.red.shade700;
              final trendIcon = isPositive
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded;

              return Padding(
                padding: .only(
                  right: 12,
                  bottom: 6,
                  top: 4,
                  left: index == 0 ? 6 : 0,
                ), //  প্রথম আইটেমের জন্য বাম মার্জিন
                child: InkWell(
                  onTap: () async {
                    final model = await Get.to(
                      () => SectorDetailsView(sectorName: sector.sectorName),
                    ) as MarketModel?;
                    if (model != null) {
                      homeCon.goBottomNabBarPage(
                        1,
                        model.orderBook!,
                        sourceScope: ExchangeScope.market,
                        selectedMarket: model,
                      );
                      homeCon.loadComanyDividentEPS(model.shortName ?? "");
                    }
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 155,
                    padding: const .symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: context.isDark
                          ? Colors.grey.shade900
                          : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: context.isDark
                            ? Colors.white12
                            : Colors.grey.shade200,
                        width: 1,
                      ),
                      //  প্রফেশনাল শ্যাডো অ্যাড করা হয়েছে
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(
                            (255.0 * (context.isDark ? 0.3 : 0.04)).round(),
                          ),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          sector.sectorName,
                          style: Get.context!.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              '${(sector.totalValue / 1000000).toStringAsFixed(1)}M',
                              style: Get.context!.textTheme.bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: context.isDark
                                        ? Colors.white70
                                        : Colors.grey.shade600,
                                  ),
                            ),
                            Container(
                              padding: const .symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: changeColor.withAlpha(
                                  26,
                                ), //  ব্যাকগ্রাউন্ড টিন্ট
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                children: [
                                  Icon(trendIcon, color: changeColor, size: 12),
                                  const SizedBox(width: 2),
                                  Text(
                                    '${sector.avgTodayChange.toStringAsFixed(2)}%',
                                    style: TextStyle(
                                      color: changeColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// ========================================================
// ========================================================
class SectorDetailsView extends StatelessWidget {
  final String sectorName;

  const SectorDetailsView({super.key, required this.sectorName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar(
        titleText: sectorName,
        titleFontSize: 16,
        isBackButtonIcon: true,
        backButtonOnClick: () => Get.back(),
        right: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // DSE | CSE; shows only for houses on both exchanges.
            const ExchangeSwitcher(scope: ExchangeScope.market),
            AppbarRightSearchTapWidget(shouldPop: true),
          ],
        ),
      ),
      body: GetBuilder<HomeController>(
        id: 'sectorSummary',
        builder: (homeCon) {
          final sectorList = homeCon.marketOverviewFeed.sectorSummaryList
              .where((s) => s.sectorName == sectorName)
              .toList();
          if (sectorList.isEmpty) {
            return const Center(child: Text("Sector data not found"));
          }

          final sector = sectorList.first;

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const .symmetric(horizontal: 10, vertical: 6),
                  padding: const .symmetric(vertical: 8, horizontal: 6),
                  decoration: BoxDecoration(
                    color: context.isDark ? Colors.grey.shade900 : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: context.isDark
                          ? Colors.white10
                          : Colors.grey.shade200,
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(
                          (255.0 * (context.isDark ? 0.3 : 0.03)).round(),
                        ),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final updatePriceWithColor =
                                NumberHelper.formatPriceChange(
                                  sector.totalChangeTk,
                                  context,
                                );
                            return RichText(
                              text: TextSpan(
                                text: sector.avgLastPrice.toStringAsFixed(1),
                                style: Get.context!.textTheme.bodySmall
                                    ?.copyWith(
                                      fontSize: AppDimens.space14,
                                      fontWeight: FontWeight.w600,
                                      color: context.textColor,
                                    ),
                                children: [
                                  TextSpan(
                                    text:
                                        ' ${updatePriceWithColor.text} (${sector.avgTodayChange.toStringAsFixed(2)}%)',
                                    style: Get.context!.textTheme.bodySmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          fontSize: AppDimens.space14,
                                          color: updatePriceWithColor.color,
                                        ),
                                  ),
                                  TextSpan(
                                    text:
                                        ' Avg: ${sector.avgVwap.toStringAsFixed(2)}',
                                    style: Get.context!.textTheme.bodySmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          fontSize: AppDimens.space14,
                                          color: context.textColor,
                                        ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  margin: const .symmetric(horizontal: 10, vertical: 6),
                  padding: const .symmetric(vertical: 8, horizontal: 6),
                  decoration: BoxDecoration(
                    color: context.isDark
                        ? Colors.grey.shade900
                        : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.isDark
                          ? Colors.white10
                          : Colors.black.withAlpha(13),
                    ),
                  ),
                  child: ResponsiveWrap(
                    minItemWidth: 50,
                    children: [
                      QuoteUIHelper.buildSingleItem(
                        context,
                        'Today',
                        '${NumberHelper.formatSigned(sector.avgTodayChange)}%',
                        NumberHelper.getColor(sector.avgTodayChange),
                      ),
                      QuoteUIHelper.buildSingleItem(
                        context,
                        '1 wk',
                        '${NumberHelper.formatSigned(sector.avg1WeekChange)}%',
                        NumberHelper.getColor(sector.avg1WeekChange),
                      ),
                      QuoteUIHelper.buildSingleItem(
                        context,
                        '1 mths',
                        '${NumberHelper.formatSigned(sector.avg1MonthChange)}%',
                        NumberHelper.getColor(sector.avg1MonthChange),
                      ),
                      QuoteUIHelper.buildSingleItem(
                        context,
                        '6 mths',
                        '${NumberHelper.formatSigned(sector.avg6MonthChange)}%',
                        NumberHelper.getColor(sector.avg6MonthChange),
                      ),
                      QuoteUIHelper.buildSingleItem(
                        context,
                        '1 yr',
                        '${NumberHelper.formatSigned(sector.avg1YearChange)}%',
                        NumberHelper.getColor(sector.avg1YearChange),
                      ),
                    ],
                  ),
                ),

                //  ২. Detailed Stats Wrap
                Container(
                  margin: const .symmetric(horizontal: 10, vertical: 6),
                  padding: const .symmetric(vertical: 8, horizontal: 6),
                  decoration: BoxDecoration(
                    color: context.isDark ? Colors.grey.shade900 : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.isDark
                          ? Colors.white10
                          : Colors.black.withAlpha(13),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(5),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: BetterResponsiveWrap(
                    minItemWidth: 60,
                    children: [
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Open:',
                        NumberFormatter.bdFormat(
                          sector.totalOpen,
                          decimalPlaces: 1,
                        ),
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'High:',
                        NumberFormatter.bdFormat(sector.totalHigh),
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Low:',
                        NumberFormatter.bdFormat(sector.totalLow),
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'YCP:',
                        NumberFormatter.bdFormat(sector.totalYcp),
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Vol:',
                        NumberFormatter.bdFormat(
                          sector.totalVolume.toDouble(),
                          decimalPlaces: 0,
                        ),
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Trades:',
                        NumberFormatter.bdFormat("${sector.totalTrades}"),
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Value:',
                        NumberFormatter.croreFormat("${sector.totalValue}"),
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Bid Qty:',
                        '${sector.totalBidQty}',
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Ask Qty:',
                        '${sector.totalAskQty}',
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Change Tk:',
                        sector.totalChangeTk.toStringAsFixed(2),
                      ),
                      QuoteUIHelper.buildPerformanceItem(
                        context,
                        'Avg Chg%:',
                        sector.avgTodayChange.toStringAsFixed(2),
                      ),
                    ],
                  ),
                ),

                Divider(
                  color: context.isDark ? Colors.white10 : Colors.grey.shade200,
                  thickness: 6,
                ),

                ReusableLiveStockList(
                  stocks: sector.stocks,
                  homeCon: Get.find<HomeController>(),
                ),
                const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ========================================================
//  3. Reusable Live Stock List
// ========================================================
class ReusableLiveStockList extends StatefulWidget {
  final List<MarketModel> stocks;
  final HomeController homeCon;

  const ReusableLiveStockList({
    super.key,
    required this.stocks,
    required this.homeCon,
  });

  @override
  State<ReusableLiveStockList> createState() => _ReusableLiveStockListState();
}

class _ReusableLiveStockListState extends State<ReusableLiveStockList> {
  String currentViewMode = 'Default';
  final List<String> viewModes = ['Default', 'Small', 'Classic'];

  @override
  Widget build(BuildContext context) {
    final dividerWidget = Divider(height: 1, color: context.dividerColor);
    final displayList = widget.stocks;

    return Column(
      children: [
        Padding(
          padding: const .fromLTRB(
            16,
            0,
            16,
            8,
          ), //  হেডার এবং লিস্টের মাঝের স্পেস অপটিমাইজড
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                "View:",
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: context.isDark ? Colors.white60 : Colors.grey[700],
                ),
              ),
              const SizedBox(width: 8),
              CommonMinimalDropdown(
                currentValue: currentViewMode,
                items: viewModes,
                onSelected: (val) {
                  setState(() {
                    currentViewMode = val;
                  });
                },
                widthDropdown: 110,
              ),
            ],
          ),
        ),

        dividerWidget,

        //  The Dynamic List View
        if (displayList.isEmpty)
          const Padding(
            padding: .all(30.0),
            child: Center(child: EmptyWidget(title: 'No items found.')),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: displayList.length,
            padding: const .symmetric(
              vertical: 8,
            ), //  লিস্টের বাইরের স্পেস কমানো হয়েছে
            separatorBuilder: (_, _) => dividerWidget,
            itemBuilder: (context, index) {
              final model = displayList[index];

              return SharedMarketListItem(
                model: model,
                index: index,
                viewMode: currentViewMode,
                searchQuery: '',
                onTap: () {
                  if (model.orderBook != null) {
                    Get.back(result: model);
                  }
                },
                onFavoriteTap: () {
                  MarketDialogHelper.showFavouriteBottomSheet(context, model);
                },
              );
            },
          ),
      ],
    );
  }
}
