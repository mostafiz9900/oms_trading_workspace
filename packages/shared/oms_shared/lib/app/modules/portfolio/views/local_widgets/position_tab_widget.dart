import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../global_widgets/custom_loader.dart';
import '../../../../global_widgets/shared_market_components.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../../global_widgets/loaders/position_loader.dart';

class PositionTabWidget extends StatelessWidget {
  const PositionTabWidget({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<PositionController>()) Get.put(PositionController());
    final homeController = Get.find<HomeController>();

    return Obx(() {
      // Re-evaluate when Portfolio's DSE/CSE switcher changes.
      ExchangeService.currentFor(ExchangeScope.portfolio);
      final viewMode = Get.find<PositionController>().selectedViewMode.value;

      return VisibleGetBuilder<PositionController>(
        builder: (positionCont) {
          if (positionCont.isLoading && positionCont.positions.data == null) {
            return const PositionLoader();
          }

          final filteredPositions = positionCont.filteredPositions;
          final totalPortfolioValue = positionCont.currentPortfolioValue;
          final summaryCost = positionCont.summaryCost;
          final summaryGain = totalPortfolioValue - summaryCost;
          final summaryGainPct = summaryCost > 0
              ? (summaryGain / summaryCost) * 100
              : 0.0;

          final String currentView = viewMode == 0
              ? 'All'
              : viewMode == 2
              ? 'Value'
              : viewMode == 3
              ? 'P&L'
              : viewMode == 4
              ? 'Change'
              : 'Last';

          return RefreshIndicator(
            onRefresh: () async {
              positionCont.initializePosition();
              homeController.userBalance();
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: const ScrollCacheExtent.pixels(600),
              slivers: [
                SliverToBoxAdapter(
                  child: _TopSummaryDashboard(
                    totalValue: totalPortfolioValue,
                    unrealizedAmount: summaryGain,
                    unrealizedPct: summaryGainPct,
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Holdings (${filteredPositions.length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        CommonMinimalDropdown(
                          currentValue: currentView,
                          items: const [
                            'All',
                            'Last',
                            'Value',
                            'P&L',
                            'Change',
                          ],
                          onSelected: (val) {
                            if (val == 'All') {
                              positionCont.selectedViewMode.value = 0;
                            } else if (val == 'Value') {
                              positionCont.selectedViewMode.value = 2;
                            } else if (val == 'P&L') {
                              positionCont.selectedViewMode.value = 3;
                            } else if (val == 'Change') {
                              positionCont.selectedViewMode.value = 4;
                            } else {
                              positionCont.selectedViewMode.value = 1;
                            }
                          },
                          widthDropdown: 105,
                        ),
                      ],
                    ),
                  ),
                ),
                if (positionCont.positions.data == null)
                  const SliverToBoxAdapter(child: CustomLoaderWidget())
                else if (filteredPositions.isEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(10),
                      child: Center(child: Text('No positions found')),
                    ),
                  )
                else if (viewMode == 0)
                  SliverToBoxAdapter(
                    child: _Pro2LineHorizontalTable(
                      positionCont: positionCont,
                      homeCont: homeController,
                      filteredPositions: filteredPositions,
                      totalPortfolioValue: totalPortfolioValue,
                      viewMode: viewMode,
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: _CompactPositionHeader(viewMode: viewMode),
                  ),
                  SliverList.builder(
                    itemCount: filteredPositions.length,
                    itemBuilder: (context, index) {
                      final position = filteredPositions[index];
                      return RepaintBoundary(
                        key: ValueKey(
                          position.id ?? position.isin ?? 'pos_$index',
                        ),
                        child: _PositionRowTile(
                          positionCont: positionCont,
                          homeCont: homeController,
                          model: position,
                          index: index,
                          viewMode: viewMode,
                          totalPortfolioValue: totalPortfolioValue,
                          isScrollable: false,
                        ),
                      );
                    },
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 50)),
              ],
            ),
          );
        },
      );
    });
  }
}

class _TopSummaryDashboard extends StatelessWidget {
  final double totalValue;
  final double unrealizedAmount;
  final double unrealizedPct;

  const _TopSummaryDashboard({
    required this.totalValue,
    required this.unrealizedAmount,
    required this.unrealizedPct,
  });

  @override
  Widget build(BuildContext context) {
    final Color pnlColor = unrealizedAmount >= 0
        ? HexColor("#22C665")
        : HexColor("#F70042");

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: context.isDark ? HexColor('#151D3B') : HexColor('#D3E0F3'),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text(
                'Market Value',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              Text(
                NumberFormatter.bdFormat(totalValue),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                'BDT',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'Gain',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              Text(
                '${unrealizedPct > 0 ? "+" : ""}${unrealizedPct.toStringAsFixed(2)}%',
                style: TextStyle(
                  color: pnlColor,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${unrealizedAmount > 0 ? "+" : ""}${NumberFormatter.bdFormat(unrealizedAmount)}',
                style: TextStyle(
                  color: pnlColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactPositionHeader extends StatelessWidget {
  const _CompactPositionHeader({required this.viewMode});

  final int viewMode;

  @override
  Widget build(BuildContext context) {
    final String col2HeaderTop, col2HeaderBottom, col3HeaderTop, col3HeaderBottom;

    if (viewMode == 1) {
      col2HeaderTop = 'Pos';
      col2HeaderBottom = 'Avg';
      col3HeaderTop = 'Last';
      col3HeaderBottom = 'Time';
    } else if (viewMode == 2) {
      col2HeaderTop = 'Value';
      col2HeaderBottom = 'Cost';
      col3HeaderTop = 'Weight%';
      col3HeaderBottom = '';
    } else if (viewMode == 3) {
      col2HeaderTop = 'Pos';
      col2HeaderBottom = 'Avg';
      col3HeaderTop = 'PL%';
      col3HeaderBottom = 'PL';
    } else {
      col2HeaderTop = 'Avg Cost';
      col2HeaderBottom = 'LTP';
      col3HeaderTop = 'SBL Val';
      col3HeaderBottom = "Today's PnL";
    }

    return Container(
      color: context.isDark ? HexColor('#151D3B') : HexColor('#D3E0F3'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const Expanded(
            flex: 3,
            child: _HeaderCell2Line(
              'Ticker',
              'Trend',
              CrossAxisAlignment.start,
              padding: EdgeInsets.only(left: 10),
            ),
          ),
          Expanded(
            flex: 2,
            child: _HeaderCell2Line(
              col2HeaderTop,
              col2HeaderBottom,
              CrossAxisAlignment.end,
              padding: const EdgeInsets.only(right: 15),
            ),
          ),
          Expanded(
            flex: 2,
            child: _HeaderCell2Line(
              col3HeaderTop,
              col3HeaderBottom,
              CrossAxisAlignment.end,
              padding: const EdgeInsets.only(right: 10),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pro2LineHorizontalTable extends StatelessWidget {
  final PositionController positionCont;
  final HomeController homeCont;
  final List<PositionModel> filteredPositions;
  final double totalPortfolioValue;
  final int viewMode;

  static const double colInstrument = 100.0;
  static const double colPositions = 90.0;
  static const double colIntraday = 90.0;
  static const double colPrices = 90.0;
  static const double colCostValue = 110.0;
  static const double colUnrealized = 100.0;
  static const double colRealized = 100.0;

  const _Pro2LineHorizontalTable({
    required this.positionCont,
    required this.homeCont,
    required this.filteredPositions,
    required this.totalPortfolioValue,
    required this.viewMode,
  });

  @override
  Widget build(BuildContext context) {
    const double totalTableWidth =
        colInstrument +
        colPositions +
        colIntraday +
        colPrices +
        colCostValue +
        colUnrealized +
        colRealized;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: MediaQuery.sizeOf(context).width,
        ),
        child: SizedBox(
          width: totalTableWidth,
          child: Column(
            children: [
              Container(
                color: context.isDark
                    ? HexColor('#151D3B')
                    : HexColor('#D3E0F3'),
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: const Row(
                  children: [
                    SizedBox(
                      width: colInstrument,
                      child: _HeaderCell2Line(
                        'Ticker',
                        'Trend',
                        CrossAxisAlignment.start,
                        padding: EdgeInsets.only(left: 10),
                      ),
                    ),
                    SizedBox(
                      width: colPositions,
                      child: _HeaderCell2Line(
                        'Total Pos',
                        'Rem. Pos',
                        CrossAxisAlignment.end,
                      ),
                    ),
                    SizedBox(
                      width: colIntraday,
                      child: _HeaderCell2Line(
                        'Int. Buy',
                        'Int. Sell',
                        CrossAxisAlignment.end,
                      ),
                    ),
                    SizedBox(
                      width: colPrices,
                      child: _HeaderCell2Line(
                        'Avg Cost',
                        'LTP',
                        CrossAxisAlignment.end,
                      ),
                    ),
                    SizedBox(
                      width: colCostValue,
                      child: _HeaderCell2Line(
                        'Total Cost',
                        'Market Val',
                        CrossAxisAlignment.end,
                      ),
                    ),
                    SizedBox(
                      width: colUnrealized,
                      child: _HeaderCell2Line(
                        'Unrealized',
                        'P&L (%)',
                        CrossAxisAlignment.end,
                      ),
                    ),
                    SizedBox(
                      width: colRealized,
                      child: _HeaderCell2Line(
                        // 'Realized',
                        'Weight %',
                        "",
                        CrossAxisAlignment.end,
                        padding: EdgeInsets.only(right: 10),
                      ),
                    ),
                  ],
                ),
              ),
              for (int index = 0; index < filteredPositions.length; index++)
                RepaintBoundary(
                  key: ValueKey(
                    filteredPositions[index].id ??
                        filteredPositions[index].isin ??
                        'hpos_$index',
                  ),
                  child: _PositionRowTile(
                    positionCont: positionCont,
                    homeCont: homeCont,
                    model: filteredPositions[index],
                    index: index,
                    viewMode: viewMode,
                    totalPortfolioValue: totalPortfolioValue,
                    isScrollable: true,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PositionRowTile extends StatelessWidget {
  const _PositionRowTile({
    required this.positionCont,
    required this.homeCont,
    required this.model,
    required this.index,
    required this.viewMode,
    required this.totalPortfolioValue,
    required this.isScrollable,
  });

  final PositionController positionCont;
  final HomeController homeCont;
  final PositionModel model;
  final int index;
  final int viewMode;
  final double totalPortfolioValue;
  final bool isScrollable;

  static const double colInstrument = _Pro2LineHorizontalTable.colInstrument;
  static const double colPositions = _Pro2LineHorizontalTable.colPositions;
  static const double colIntraday = _Pro2LineHorizontalTable.colIntraday;
  static const double colPrices = _Pro2LineHorizontalTable.colPrices;
  static const double colCostValue = _Pro2LineHorizontalTable.colCostValue;
  static const double colUnrealized = _Pro2LineHorizontalTable.colUnrealized;
  static const double colRealized = _Pro2LineHorizontalTable.colRealized;

  String _formatTime(String? rawTime) {
    if (rawTime == null || rawTime.isEmpty) return "14:05:29";
    try {
      final parts = rawTime.split(':');
      if (parts.length >= 3) {
        return "${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}:${parts[2].split('.')[0].padLeft(2, '0')}";
      } else if (parts.length == 2) {
        return "${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}:00";
      }
    } catch (_) {}
    return rawTime;
  }

  @override
  Widget build(BuildContext context) {
    final MarketModel marketData = positionCont.getMarketData(model.isin);
    final bool isEven = index % 2 == 0;

    // Direct values from model
    int totalQty = model.totalQty ?? 0;
    // int intQty = model.initialQuantity ?? 0;
    int remQty = model.sellablePosition ?? 0; // Rem. Pos = sellablePosition
    int intBuyQty = model.intradayBuyQuantity ?? 0;
    int intSellQty = model.intradaySellQuantity ?? 0;

    double avgPrice = model.avgPrice ?? 0.0;
    double totalCost = model.totalCost ?? 0.0;
    double realizedPnL = model.realizedPnl ?? 0.0; // Direct from response

    // Calculations
    double activeLast = marketData.activeLast;
    double marketValue = totalQty * activeLast;

    double unrealizedPnL = marketValue - totalCost;
    double gainLossPct = totalCost > 0
        ? (unrealizedPnL / totalCost) * 100
        : 0.0;

    final double weightPct = totalPortfolioValue > 0
        ? (marketValue / totalPortfolioValue) * 100
        : 0.0;

    String instrumentName = model.securityCode?.toUpperCase() ?? "N/A";
    double dayAbsChg = marketData.activePrice - (marketData.reference ?? 0.0);
    double dayPctChg = marketData.d?.toDouble() ?? 0.0;

    String dayIcon = dayAbsChg > 0 ? "▲" : (dayAbsChg < 0 ? "▼" : "▬");
    String dayTrendText =
        '$dayIcon ${dayAbsChg.abs().toStringAsFixed(2)} (${dayPctChg.abs().toStringAsFixed(2)}%)';
    Color dayTrendColor = dayAbsChg > 0
        ? HexColor("#22C665")
        : (dayAbsChg < 0
              ? HexColor("#F70042")
              : context.textColor.withAlpha(153));

    Color unPnLColor = unrealizedPnL >= 0
        ? HexColor("#22C665")
        : HexColor("#F70042");
    Color realPnLColor = realizedPnL >= 0
        ? HexColor("#22C665")
        : HexColor("#F70042");
    String unPnLSign = unrealizedPnL > 0 ? "+" : (unrealizedPnL < 0 ? "-" : "");
    // String realPnLSign = realizedPnL > 0 ? "+" : (realizedPnL < 0 ? "-" : "");
    Widget rowContent;

    if (isScrollable) {
      rowContent = Row(
        children: [
          SizedBox(
            width: colInstrument,
            child: _DataCell2Line(
              topText: instrumentName,
              bottomText: dayTrendText,
              alignment: CrossAxisAlignment.start,
              topBold: true,
              bottomColor: dayTrendColor,
              padding: const EdgeInsets.only(left: 10),
            ),
          ),
          SizedBox(
            width: colPositions,
            child: _DataCell2Line(
              topText: NumberFormatter.bdFormat(totalQty, decimalPlaces: 0),
              bottomText: NumberFormatter.bdFormat(remQty, decimalPlaces: 0),
              alignment: CrossAxisAlignment.end,
              topBold: true,
              bottomColor: context.textColor.withAlpha(179),
            ),
          ),
          SizedBox(
            width: colIntraday,
            child: _DataCell2Line(
              topText: NumberFormatter.bdFormat(intBuyQty, decimalPlaces: 0),
              bottomText: NumberFormatter.bdFormat(
                intSellQty,
                decimalPlaces: 0,
              ),
              alignment: CrossAxisAlignment.end,
              topBold: true,
              bottomColor: context.textColor.withAlpha(179),
            ),
          ),
          SizedBox(
            width: colPrices,
            child: _DataCell2Line(
              topText: avgPrice.toStringAsFixed(2),
              bottomText: activeLast.toStringAsFixed(2),
              alignment: CrossAxisAlignment.end,
            ),
          ),
          SizedBox(
            width: colCostValue,
            child: _DataCell2Line(
              topText: NumberFormatter.bdFormat(model.totalCost),
              bottomText: NumberFormatter.bdFormat(marketValue),
              alignment: CrossAxisAlignment.end,
              bottomBold: true,
            ),
          ),
          SizedBox(
            width: colUnrealized,
            child: _DataCell2Line(
              topText:
                  '$unPnLSign${NumberFormatter.bdFormat(unrealizedPnL.abs())}',
              bottomText: '$unPnLSign${gainLossPct.abs().toStringAsFixed(2)}%',
              alignment: CrossAxisAlignment.end,
              topColor: unPnLColor,
              topBold: true,
              bottomColor: unPnLColor,
              bottomBold: true,
            ),
          ),
          SizedBox(
            width: colRealized,
            child: _DataCell2Line(
              // topText:
              //     '$realPnLSign${NumberFormatter.bdFormat(realizedPnL.abs())}',
              topText: '${weightPct.toStringAsFixed(2)}%',
              bottomText: "",
              alignment: CrossAxisAlignment.end,
              topColor: realPnLColor,
              topBold: true,
              padding: const EdgeInsets.only(right: 10),
            ),
          ),
        ],
      );
    } else {
      String col2DataTop, col2DataBottom, col3DataTop, col3DataBottom;
      bool col2TopBold = false,
          col2BottomBold = false,
          col3TopBold = false,
          col3BottomBold = false;
      Color? col2TopColor, col2BottomColor, col3TopColor, col3BottomColor;

      if (viewMode == 1) {
        col2DataTop = NumberFormatter.bdFormat(totalQty, decimalPlaces: 0);
        col2DataBottom = '${avgPrice.toStringAsFixed(2)} BDT';
        col2TopBold = true;
        col2BottomColor = context.textColor.withAlpha(179);
        col3DataTop = activeLast.toStringAsFixed(2);
        col3DataBottom = _formatTime(marketData.lastTradeTime);
        col3TopColor = (marketData.d ?? 0) >= 0
            ? HexColor("#22C665")
            : HexColor("#F70042");
        col3TopBold = true;
        col3BottomColor = context.textColor.withAlpha(179);
      } else if (viewMode == 2) {
        col2DataTop = NumberFormatter.bdFormat(marketValue);
        col2DataBottom = NumberFormatter.bdFormat(model.totalCost);
        col2TopBold = true;
        col2BottomColor = context.textColor.withAlpha(179);
        col3DataTop = '${weightPct.toStringAsFixed(2)}%';
        col3DataBottom = '';
        col3TopBold = true;
      } else if (viewMode == 3) {
        col2DataTop = NumberFormatter.bdFormat(totalQty, decimalPlaces: 0);
        col2DataBottom = '${avgPrice.toStringAsFixed(2)} BDT';
        col2TopBold = true;
        col2BottomColor = context.textColor.withAlpha(179);
        col3DataTop = '$unPnLSign${gainLossPct.abs().toStringAsFixed(2)}%';
        col3DataBottom = unrealizedPnL.abs() >= 1000
            ? '$unPnLSign${(unrealizedPnL.abs() / 1000).toStringAsFixed(2)}K'
            : '$unPnLSign${unrealizedPnL.abs().toStringAsFixed(2)}';
        col3TopColor = unPnLColor;
        col3TopBold = true;
        col3BottomColor = unPnLColor;
        col3BottomBold = true;
      } else {
        col2DataTop = avgPrice.toStringAsFixed(2);
        col2DataBottom = activeLast.toStringAsFixed(2);
        col3DataTop = NumberFormatter.bdFormat(marketValue);
        col3DataBottom =
            '${realizedPnL > 0 ? "+" : ""}${NumberFormatter.bdFormat(realizedPnL)}';
        col3TopColor = HexColor("#007BFF");
        col3TopBold = true;
        col3BottomColor = realPnLColor;
        col3BottomBold = true;
      }

      rowContent = Row(
        children: [
          Expanded(
            flex: 3,
            child: _DataCell2Line(
              topText: instrumentName,
              bottomText: dayTrendText,
              alignment: CrossAxisAlignment.start,
              topBold: true,
              bottomColor: dayTrendColor,
              padding: const EdgeInsets.only(left: 10),
            ),
          ),
          Expanded(
            flex: 2,
            child: _DataCell2Line(
              topText: col2DataTop,
              bottomText: col2DataBottom,
              alignment: CrossAxisAlignment.end,
              topBold: col2TopBold,
              bottomBold: col2BottomBold,
              topColor: col2TopColor,
              bottomColor: col2BottomColor,
              padding: const EdgeInsets.only(right: 15),
            ),
          ),
          Expanded(
            flex: 2,
            child: _DataCell2Line(
              topText: col3DataTop,
              bottomText: col3DataBottom,
              alignment: CrossAxisAlignment.end,
              topBold: col3TopBold,
              bottomBold: col3BottomBold,
              topColor: col3TopColor,
              bottomColor: col3BottomColor,
              padding: const EdgeInsets.only(right: 10),
            ),
          ),
        ],
      );
    }

    return InkWell(
      onTap: () {
        if (marketData.isValidShare &&
            marketData.orderBook != null &&
            marketData.shortName != null) {
          homeCont.goBottomNabBarPage(
            5,
            marketData.orderBook!,
            sourceScope: ExchangeScope.portfolio,
            selectedMarket: marketData,
          );
          homeCont.tradPriceTextEditField.text =
              (marketData.last?.toStringAsFixed(2) ?? '0.00');
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: isEven
              ? Theme.of(context).scaffoldBackgroundColor
              : context.tapBg,
          border: Border(
            bottom: BorderSide(color: context.borderSideColor.withAlpha(128)),
          ),
        ),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: rowContent,
      ),
    );
  }
}

class _HeaderCell2Line extends StatelessWidget {
  final String topTitle;
  final String bottomTitle;
  final CrossAxisAlignment alignment;
  final EdgeInsetsGeometry? padding;

  const _HeaderCell2Line(
    this.topTitle,
    this.bottomTitle,
    this.alignment, {
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 5),
      child: Column(
        crossAxisAlignment: alignment,
        children: [
          Text(
            topTitle,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: context.textColor,
            ),
          ),
          if (bottomTitle.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              bottomTitle,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: context.textColor.withAlpha(179),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DataCell2Line extends StatelessWidget {
  final String topText;
  final String bottomText;
  final CrossAxisAlignment alignment;
  final EdgeInsetsGeometry? padding;
  final Color? topColor;
  final Color? bottomColor;
  final bool topBold;
  final bool bottomBold;

  const _DataCell2Line({
    required this.topText,
    required this.bottomText,
    required this.alignment,
    this.padding,
    this.topColor,
    this.bottomColor,
    this.topBold = false,
    this.bottomBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.symmetric(horizontal: 5),
      child: Column(
        crossAxisAlignment: alignment,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: alignment == CrossAxisAlignment.end
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: Text(
              topText,
              style: TextStyle(
                fontSize: 13,
                fontWeight: topBold ? FontWeight.bold : FontWeight.w500,
                color: topColor ?? context.textColor,
              ),
            ),
          ),
          if (bottomText.isNotEmpty) ...[
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: alignment == CrossAxisAlignment.end
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Text(
                bottomText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: bottomBold ? FontWeight.bold : FontWeight.w500,
                  color: bottomColor ?? context.textColor,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
