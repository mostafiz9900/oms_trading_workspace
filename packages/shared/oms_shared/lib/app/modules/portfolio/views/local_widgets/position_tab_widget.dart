import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/values/colors.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../global_widgets/custom_loader.dart';
import '../../../../global_widgets/shared_market_components.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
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

          final allCount = positionCont.positions.data?.length ?? 0;
          final filteredPositions = positionCont.filteredPositions;
          final totalPortfolioValue = positionCont.currentPortfolioValue;
          final summaryCost = positionCont.summaryCost;
          final summaryGain = totalPortfolioValue - summaryCost;
          final summaryGainPct = summaryCost > 0
              ? (summaryGain / summaryCost) * 100
              : 0.0;
          // Temporarily disabled with Invested & Day P&L strip in _TopSummaryDashboard:
          // final dayPnl = positionCont.totalDayPnL;
          // final dayPnlPct = positionCont.totalDayPnLPercentage;
          // final realizedPnl = positionCont.totalRealizedPnL;
          final sectorSlices = positionCont.sectorAllocation;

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
                    // investedValue: summaryCost,
                    // dayPnlAmount: dayPnl,
                    // dayPnlPct: dayPnlPct,
                    // realizedPnlAmount: realizedPnl,
                  ),
                ),
                if (sectorSlices.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _SectorAllocationCard(slices: sectorSlices),
                  ),
                SliverToBoxAdapter(
                  child: _PositionControlsBar(
                    positionCont: positionCont,
                    totalCount: allCount,
                    currentView: currentView,
                    onViewSelected: (val) {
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
  // Temporarily disabled (uncomment with Invested & Day P&L row below):
  // final double investedValue;
  // final double dayPnlAmount;
  // final double dayPnlPct;
  // final double realizedPnlAmount;

  const _TopSummaryDashboard({
    required this.totalValue,
    required this.unrealizedAmount,
    required this.unrealizedPct,
    // required this.investedValue,
    // required this.dayPnlAmount,
    // required this.dayPnlPct,
    // required this.realizedPnlAmount,
  });

  @override
  Widget build(BuildContext context) {
    final posColor = QuoteUIHelper.positiveColor(context);
    final negColor = QuoteUIHelper.negativeColor(context);
    final muted = QuoteUIHelper.labelColor(context);
    final Color pnlColor = unrealizedAmount >= 0 ? posColor : negColor;
    // final Color dayColor = dayPnlAmount >= 0 ? posColor : negColor;
    // final Color realizedColor = realizedPnlAmount >= 0 ? posColor : negColor;
    // final showRealized = realizedPnlAmount.abs() >= 0.01;
    // final daySign = dayPnlAmount > 0 ? '+' : '';
    // final realizedSign = realizedPnlAmount > 0 ? '+' : '';

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: context.isDark ? HexColor('#151D3B') : HexColor('#D3E0F3'),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: context.borderSideColor.withValues(alpha: 0.45),
          width: 0.7,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Market Value',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${NumberFormatter.bdFormat(totalValue)} BDT',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Gain',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${unrealizedPct > 0 ? "+" : ""}${unrealizedPct.toStringAsFixed(2)}%',
                        maxLines: 1,
                        style: TextStyle(
                          color: pnlColor,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${unrealizedAmount > 0 ? "+" : ""}${NumberFormatter.bdFormat(unrealizedAmount)}',
                        maxLines: 1,
                        style: TextStyle(
                          color: pnlColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          /* Invested / Day P&L / Realized strip (temporarily disabled)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Divider(
              height: 1,
              thickness: 0.6,
              color: context.borderSideColor.withValues(alpha: 0.55),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _SummaryMiniStat(
                  label: 'Invested',
                  value: NumberFormatter.bdFormat(investedValue),
                  align: CrossAxisAlignment.start,
                ),
              ),
              Expanded(
                child: _SummaryMiniStat(
                  valueKey: const Key('position_day_pnl'),
                  label: 'Day P&L',
                  value:
                      '$daySign${NumberFormatter.bdFormat(dayPnlAmount)} ($daySign${dayPnlPct.toStringAsFixed(2)}%)',
                  valueColor: dayColor,
                  align: showRealized
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.end,
                ),
              ),
              if (showRealized)
                Expanded(
                  child: _SummaryMiniStat(
                    valueKey: const Key('position_realized_pnl'),
                    label: 'Realized',
                    value:
                        '$realizedSign${NumberFormatter.bdFormat(realizedPnlAmount)}',
                    valueColor: realizedColor,
                    align: CrossAxisAlignment.end,
                  ),
                ),
            ],
          ),
          */
        ],
      ),
    );
  }
}

/* Temporarily disabled with Invested & Day P&L strip above
class _SummaryMiniStat extends StatelessWidget {
  const _SummaryMiniStat({
    required this.label,
    required this.value,
    required this.align,
    this.valueColor,
    this.valueKey,
  });

  final String label;
  final String value;
  final CrossAxisAlignment align;
  final Color? valueColor;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final muted = QuoteUIHelper.labelColor(context);
    final boxAlign = align == CrossAxisAlignment.start
        ? Alignment.centerLeft
        : align == CrossAxisAlignment.end
        ? Alignment.centerRight
        : Alignment.center;
    return Column(
      crossAxisAlignment: align,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: muted,
          ),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: boxAlign,
          child: Text(
            value,
            key: valueKey,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: valueColor ?? context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
*/

class _SectorAllocationCard extends StatefulWidget {
  const _SectorAllocationCard({required this.slices});

  final List<SectorAllocationSlice> slices;

  @override
  State<_SectorAllocationCard> createState() => _SectorAllocationCardState();
}

class _SectorAllocationCardState extends State<_SectorAllocationCard> {
  bool _expanded = false;

  static const _palette = <Color>[
    Color(0xFF2563EB),
    Color(0xFF16A34A),
    Color(0xFFD97706),
    Color(0xFF7C3AED),
    Color(0xFF0891B2),
    Color(0xFFDB2777),
    Color(0xFF64748B),
  ];

  @override
  Widget build(BuildContext context) {
    final slices = widget.slices;
    if (slices.isEmpty) return const SizedBox.shrink();
    final top = slices.first;
    final muted = QuoteUIHelper.labelColor(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(10, 2, 10, 4),
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: context.borderSideColor.withValues(alpha: 0.6),
          width: 0.7,
        ),
      ),
      child: InkWell(
        key: const Key('position_sector_toggle'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.donut_large_rounded,
                    size: 14,
                    color: ColorConstants.secondaryColorLight,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Sectors (${slices.length})',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: context.textColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Top: ${top.sector} ${top.weightPercent.toStringAsFixed(1)}%',
                      maxLines: 1,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: muted,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 6,
                  child: Row(
                    children: [
                      for (var i = 0; i < slices.length; i++)
                        Expanded(
                          flex: (slices[i].weightPercent * 10).round().clamp(
                            1,
                            1000,
                          ),
                          child: Container(
                            margin: EdgeInsets.only(
                              right: i < slices.length - 1 ? 1.5 : 0,
                            ),
                            color: _palette[i % _palette.length],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_expanded) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    for (var i = 0; i < slices.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _palette[i % _palette.length].withValues(
                            alpha: context.isDark ? 0.18 : 0.09,
                          ),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _palette[i % _palette.length].withValues(
                              alpha: 0.35,
                            ),
                            width: 0.6,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: _palette[i % _palette.length],
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${slices[i].sector} ${slices[i].weightPercent.toStringAsFixed(1)}%',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: context.textColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PositionControlsBar extends StatefulWidget {
  const _PositionControlsBar({
    required this.positionCont,
    required this.totalCount,
    required this.currentView,
    required this.onViewSelected,
  });

  final PositionController positionCont;
  final int totalCount;
  final String currentView;
  final ValueChanged<String> onViewSelected;

  @override
  State<_PositionControlsBar> createState() => _PositionControlsBarState();
}

class _PositionControlsBarState extends State<_PositionControlsBar> {
  late final TextEditingController _searchController;

  static const _sortOptions =
      <({String label, String keyTag, PositionSortMode mode})>[
        (label: 'Default', keyTag: 'default', mode: PositionSortMode.defaultOrder),
        (label: 'P&L %', keyTag: 'pnl', mode: PositionSortMode.pnlPctDesc),
        (label: 'Day %', keyTag: 'day', mode: PositionSortMode.dayPctDesc),
        (label: 'Value', keyTag: 'value', mode: PositionSortMode.valueDesc),
        (label: 'A–Z', keyTag: 'az', mode: PositionSortMode.symbolAsc),
      ];

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.positionCont.searchQuery,
    );
  }

  @override
  void didUpdateWidget(covariant _PositionControlsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.positionCont.searchQuery.isEmpty &&
        _searchController.text.isNotEmpty) {
      _searchController.clear();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final muted = QuoteUIHelper.labelColor(context);
    final accent = ColorConstants.secondaryColorLight;
    final hasQuery = widget.positionCont.searchQuery.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.totalCount > 0) ...[
            SizedBox(
              height: 34,
              child: TextField(
                key: const Key('position_search_field'),
                controller: _searchController,
                onChanged: widget.positionCont.updateSearchQuery,
                style: TextStyle(fontSize: 12.5, color: context.textColor),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: context.tapBg,
                  hintText: 'Search symbol, company, sector...',
                  hintStyle: TextStyle(fontSize: 12, color: muted),
                  prefixIcon: Icon(Icons.search_rounded, size: 17, color: muted),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  suffixIcon: hasQuery
                      ? IconButton(
                          key: const Key('position_search_clear'),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          icon: Icon(Icons.close_rounded, size: 16, color: muted),
                          onPressed: () {
                            _searchController.clear();
                            widget.positionCont.updateSearchQuery('');
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          Row(
            children: [
              if (widget.totalCount > 0)
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 6,
                      children: [
                        for (final opt in _sortOptions)
                          Builder(
                            builder: (context) {
                              final selected =
                                  widget.positionCont.sortMode == opt.mode;
                              return InkWell(
                                key: ValueKey('position_sort_${opt.keyTag}'),
                                borderRadius: BorderRadius.circular(14),
                                onTap: () =>
                                    widget.positionCont.setSortMode(opt.mode),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? accent.withValues(
                                            alpha: context.isDark ? 0.25 : 0.14,
                                          )
                                        : context.tapBg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: selected
                                          ? accent
                                          : context.borderSideColor.withValues(
                                              alpha: 0.45,
                                            ),
                                      width: selected ? 1.0 : 0.7,
                                    ),
                                  ),
                                  child: Text(
                                    opt.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: selected ? accent : muted,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: 8),
              CommonMinimalDropdown(
                currentValue: widget.currentView,
                items: const ['All', 'Last', 'Value', 'P&L', 'Change'],
                onSelected: widget.onViewSelected,
                widthDropdown: 95,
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
