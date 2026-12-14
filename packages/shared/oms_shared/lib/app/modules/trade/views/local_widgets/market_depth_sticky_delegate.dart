import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/values/colors.dart';
import '../../../../core/values/dimens.dart';
import '../../../home/controllers/home_controller.dart';

import 'package:material_ui/material_ui.dart';

import '../../../../data/models/response/market_depth_model.dart'
    show MarketDepthModel;

import '../../../quote/views/local_widgets/market_depth_single_widget.dart';
import 'trade_guide_content.dart';
import 'trade_info_icon.dart';

// 🟢 Delegate এবং Table আগের মতোই থাকবে
class MarketDepthStickyDelegate extends SliverPersistentHeaderDelegate {
  static const int collapsedRows = 3;
  static const int maxExpandedVisibleRows = 10;
  static const double headerHeight = 24.0;
  static const double rowHeight = 24.0;
  static const double toggleButtonHeight = 24.0;
  static const double borderAllowance = 2.0;
  static const double bottomGap = 5.0;

  final HomeController homeController;
  final Color backgroundColor;

  // Snapshot depth state at build time so maxExtent and build() always agree.
  // Reading live mutable lists inside maxExtent caused RenderSliverPinnedPersistentHeader
  // to compute layoutExtent > paintExtent (0.0) when depth arrived before a rebuild.
  final List<MarketDepthModel> _buys;
  final List<MarketDepthModel> _sells;
  final bool _isExpanded;
  final double _extent;

  MarketDepthStickyDelegate({
    required this.homeController,
    required this.backgroundColor,
  }) : _buys = List<MarketDepthModel>.unmodifiable(
         homeController.shownMarket.buys,
       ),
       _sells = List<MarketDepthModel>.unmodifiable(
         homeController.shownMarket.sells,
       ),
       _isExpanded = homeController.isMarketDepthExpanded,
       _extent = _computeExtent(
         homeController.shownMarket.buys.length,
         homeController.shownMarket.sells.length,
         homeController.isMarketDepthExpanded,
       );

  static double _computeExtent(int buyLen, int sellLen, bool isExpanded) {
    final int totalMaxRows = buyLen > sellLen ? buyLen : sellLen;
    if (totalMaxRows == 0) return 0.0;
    final bool showButton = totalMaxRows > collapsedRows;
    final int displayRows = (showButton && !isExpanded)
        ? collapsedRows
        : (totalMaxRows > maxExpandedVisibleRows
              ? maxExpandedVisibleRows
              : totalMaxRows);
    final double buttonHeight = showButton ? toggleButtonHeight : 0.0;
    return headerHeight +
        1.0 +
        (displayRows * rowHeight) +
        buttonHeight +
        borderAllowance +
        bottomGap;
  }

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    if (_extent == 0.0) {
      return const SizedBox.shrink();
    }
    return Container(
      height: _extent,
      width: double.infinity,
      color: backgroundColor,
      alignment: Alignment.topCenter,
      child: _QytPriceTableWidget(
        homeController: homeController,
        buys: _buys,
        sells: _sells,
        isExpanded: _isExpanded,
      ),
    );
  }

  @override
  double get maxExtent => _extent;

  @override
  double get minExtent => _extent;

  @override
  bool shouldRebuild(covariant MarketDepthStickyDelegate oldDelegate) => true;
}

class _QytPriceTableWidget extends StatelessWidget {
  const _QytPriceTableWidget({
    required this.homeController,
    required this.buys,
    required this.sells,
    required this.isExpanded,
  });
  final HomeController homeController;
  final List<MarketDepthModel> buys;
  final List<MarketDepthModel> sells;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    if (buys.isEmpty && sells.isEmpty) return const SizedBox.shrink();

    final int maxBuyQty = buys.fold(
      0,
      (max, e) => (e.q ?? 0) > max ? (e.q ?? 0) : max,
    );
    final int maxSellQty = sells.fold(
      0,
      (max, e) => (e.q ?? 0) > max ? (e.q ?? 0) : max,
    );
    int totalMaxRows = buys.length > sells.length ? buys.length : sells.length;
    bool showButton = totalMaxRows > MarketDepthStickyDelegate.collapsedRows;
    int itemLength = (showButton && !isExpanded)
        ? MarketDepthStickyDelegate.collapsedRows
        : totalMaxRows;

    final rowsColumn = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < itemLength; index++)
          SizedBox(
            height: MarketDepthStickyDelegate.rowHeight,
            child: Row(
              children: [
                Expanded(
                  child: index < buys.length
                      ? BidRowItem(
                          model: buys[index],
                          maxQty: maxBuyQty,
                          onTap: () =>
                              homeController.onRowTapUpdatePrice(buys[index].p),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: index < sells.length
                      ? AskRowItem(
                          model: sells[index],
                          maxQty: maxSellQty,
                          onTap: () => homeController.onRowTapUpdatePrice(
                            sells[index].p,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );

    final Widget rowsSection =
        itemLength > MarketDepthStickyDelegate.maxExpandedVisibleRows
        ? SizedBox(
            height:
                MarketDepthStickyDelegate.maxExpandedVisibleRows *
                MarketDepthStickyDelegate.rowHeight,
            child: SingleChildScrollView(child: rowsColumn),
          )
        : rowsColumn;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        4,
        0,
        4,
        MarketDepthStickyDelegate.bottomGap,
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            width: 0.8,
            color: context.borderSideColor.withValues(alpha: 0.65),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7.2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.space12,
                      ),
                      decoration: BoxDecoration(
                        color: context.isDark
                            ? HexColor('#223167')
                            : HexColor('#EBF2FC'),
                      ),
                      height: MarketDepthStickyDelegate.headerHeight,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Qty",
                            style: TextStyle(
                              color: ColorConstants.blueColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const TradeInfoIcon(
                                topic: TradeGuideTopic.depth,
                                size: 13,
                              ),
                              Text(
                                "Bid",
                                style: TextStyle(
                                  color: ColorConstants.blueColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.space12,
                      ),
                      height: MarketDepthStickyDelegate.headerHeight,
                      decoration: BoxDecoration(
                        color: context.isDark
                            ? HexColor('#1F2B55')
                            : HexColor('#D3E0F3'),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Ask",
                            style: TextStyle(
                              color: ColorConstants.blueColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                          Text(
                            "Qty",
                            style: TextStyle(
                              color: ColorConstants.blueColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 1),
              rowsSection,
              if (showButton)
                Material(
                  color: context.isDark
                      ? HexColor('#223167').withAlpha(153)
                      : HexColor('#EBF2FC').withAlpha(204),
                  child: InkWell(
                    onTap: () => homeController.toggleMarketDepth(),
                    child: Container(
                      height: MarketDepthStickyDelegate.toggleButtonHeight,
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            isExpanded ? "Show Less" : "Show More",
                            style: TextStyle(
                              color: ColorConstants.blueColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 10.5,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            isExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            color: ColorConstants.blueColor,
                            size: 15,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
