import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/extensions/app_context.dart';
import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/utils/helpers/formatter_helper.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/colors.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/models/response/order_summary_model.dart';
import '../../../data/models/response/user_profile.dart';
import '../../../data/services/exchange_service.dart';
import '../../../data/services/order_summary_pdf_export.dart';
import '../../../global_widgets/loaders/order_list_loader.dart';
import '../../home/controllers/home_controller.dart';
import '../controllers/order_summary_controller.dart';

/// Portfolio → "Order Summary": today's executed buy / sell totals and the
/// executions list, live from the order-summary socket, with a PDF export.
/// An investor sees only their own account, so the list is by stock with
/// the client code once; a trader login (several clients) gets a client
/// code on every row.
class OrderSummaryTabWidget extends StatelessWidget {
  const OrderSummaryTabWidget({super.key});

  @override
  Widget build(BuildContext context) {
    // Registered lazily by HomeBinding; created (and its socket opened) the
    // first time this tab is shown.
    if (!Get.isRegistered<OrderSummaryController>()) {
      Get.put(OrderSummaryController());
    }

    return GetBuilder<OrderSummaryController>(
      builder: (con) {
        final data = con.orderSummaryData;

        if (data == null) {
          if (con.hasError) {
            return _ErrorState(
              message: con.errorMessage,
              onRetry: con.refreshData,
            );
          }
          return const OrderListLoader();
        }

        final clientOrders = [...?data.clientOrders]
          ..sort(
            (a, b) => '${a.symbol}${a.clientCode}'.compareTo(
              '${b.symbol}${b.clientCode}',
            ),
          );
        final clientCodes = clientOrders
            .map((o) => o.clientCode)
            .whereType<String>()
            .toSet();
        final total = _side(data, 'TOTAL');
        final buy = _side(data, 'BUY');
        final sell = _side(data, 'SELL');
        final isEmpty = clientOrders.isEmpty && (total?.orders ?? 0) == 0;

        return RefreshIndicator(
          onRefresh: () async => con.refreshData(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 16),
            children: [
              Center(
                child: ConstrainedBox(
                  // Readable width on tablets / web; full width on phones.
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      if (con.isLoading)
                        const LinearProgressIndicator(minHeight: 2),
                      if (isEmpty)
                        const _EmptyState()
                      else ...[
                        _PdfButton(
                          data: data,
                          user: con.homeController.userInfo.userDetail,
                        ),
                        _TotalCard(
                          total: total,
                          buy: buy,
                          sell: sell,
                          reconnecting: con.hasError,
                        ),
                        Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: _SideCard(
                                title: 'Buy',
                                summary: buy,
                                color: ColorConstants.upColor,
                                icon: Icons.south_west_rounded,
                              ),
                            ),
                            Expanded(
                              child: _SideCard(
                                title: 'Sell',
                                summary: sell,
                                color: ColorConstants.downColor,
                                icon: Icons.north_east_rounded,
                              ),
                            ),
                          ],
                        ),
                        _ClientOrdersCard(
                          orders: clientOrders,
                          // One client (an investor): its code once, in the
                          // header; several (a trader): on every row.
                          singleClient: clientCodes.length <= 1
                              ? (clientCodes.firstOrNull ??
                                    con
                                        .homeController
                                        .userInfo
                                        .userDetail
                                        ?.investorCode)
                              : null,
                          clientCount: clientCodes.length,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static Summary? _side(OrderSummaryData data, String side) =>
      data.summary?.firstWhereOrNull((s) => s.side?.toUpperCase() == side);
}

// ----------------------------------------------------------------------
//  Cards
// ----------------------------------------------------------------------
class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = 12});

  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.borderSideColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.18 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({
    required this.total,
    required this.buy,
    required this.sell,
    required this.reconnecting,
  });

  final Summary? total;
  final Summary? buy;
  final Summary? sell;
  final bool reconnecting;

  @override
  Widget build(BuildContext context) {
    final buyValue = buy?.execVal ?? 0;
    final sellValue = sell?.execVal ?? 0;
    final both = buyValue + sellValue;
    final textTheme = Theme.of(context).textTheme;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  "Today's executed value",
                  style: textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _muted(context),
                  ),
                ),
              ),
              _LiveBadge(reconnecting: reconnecting),
            ],
          ),
          _Amount(value: total?.execVal ?? both, fontSize: 22),
          Row(
            spacing: 6,
            children: [
              _Stat(label: 'Orders', value: '${total?.orders ?? 0}'),
              _Stat(
                label: 'Quantity',
                value: NumberFormatter.bdFormatInt(total?.quantity ?? 0),
              ),
              _Stat(label: 'Filled', value: _percent(total?.filled)),
            ],
          ),
          if (both > 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 6,
                child: Row(
                  children: [
                    if (buyValue > 0)
                      Expanded(
                        flex: (buyValue / both * 1000).round().clamp(1, 1000),
                        child: ColoredBox(color: ColorConstants.upColor),
                      ),
                    if (sellValue > 0)
                      Expanded(
                        flex: (sellValue / both * 1000).round().clamp(1, 1000),
                        child: ColoredBox(color: ColorConstants.downColor),
                      ),
                  ],
                ),
              ),
            ),
            Row(
              children: [
                _Legend(
                  color: ColorConstants.upColor,
                  text: 'Buy ${_share(buyValue, both)}',
                ),
                const Spacer(),
                _Legend(
                  color: ColorConstants.downColor,
                  text: 'Sell ${_share(sellValue, both)}',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _share(double part, double whole) =>
      whole <= 0 ? '0%' : '${(part / whole * 100).toStringAsFixed(0)}%';
}

class _SideCard extends StatelessWidget {
  const _SideCard({
    required this.title,
    required this.summary,
    required this.color,
    required this.icon,
  });

  final String title;
  final Summary? summary;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final filled = ((summary?.filled ?? 0) / 100).clamp(0.0, 1.0);
    final textTheme = Theme.of(context).textTheme;

    return _Card(
      padding: 10,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Row(
            spacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(icon, size: 13, color: color),
              ),
              Text(
                title,
                style: textTheme.titleSmall?.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: context.textColor,
                ),
              ),
            ],
          ),
          _Amount(value: summary?.execVal ?? 0, fontSize: 15.5, color: color),
          Text(
            'Qty ${NumberFormatter.bdFormatInt(summary?.quantity ?? 0)}'
            ' · ${_orders(summary?.orders ?? 0)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.textColor,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: filled,
                  minHeight: 5,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
              ),
              Text(
                'Filled ${_percent(summary?.filled)}',
                style: textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: _muted(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClientOrdersCard extends StatefulWidget {
  const _ClientOrdersCard({
    required this.orders,
    required this.singleClient,
    required this.clientCount,
  });

  final List<ClientOrder> orders;

  /// Code of the only client, shown once; null = several clients.
  final String? singleClient;
  final int clientCount;

  @override
  State<_ClientOrdersCard> createState() => _ClientOrdersCardState();
}

class _ClientOrdersCardState extends State<_ClientOrdersCard> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _sortByNetDesc = false;

  bool get _many => widget.clientCount > 1;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  MarketModel? _findMarketForSymbol(String? rawSymbol) {
    final target = (rawSymbol ?? '').trim().toUpperCase();
    if (target.isEmpty || !Get.isRegistered<HomeController>()) return null;
    final quotes = Get.find<HomeController>().portfolioFeed.quotes;
    MarketModel? fallback;
    for (final q in quotes) {
      if (q.orderBook == null) continue;
      final matches =
          (q.shortName ?? '').trim().toUpperCase() == target ||
          (q.filterName ?? '').trim().toUpperCase() == target ||
          (q.ticker ?? '').trim().toUpperCase() == target;
      if (!matches) continue;
      final group = (q.group ?? '').trim().toUpperCase();
      if (group == 'PUBLIC') return q;
      fallback ??= q;
    }
    return fallback;
  }

  void _openStockDetails(MarketModel market) {
    final ob = market.orderBook;
    if (ob == null || !Get.isRegistered<HomeController>()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    Get.find<HomeController>().goBottomNabBarPage(
      1,
      ob,
      sourceScope: ExchangeScope.portfolio,
      selectedMarket: market,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = _muted(context);
    final accent = ColorConstants.secondaryColorLight;

    final filtered = _query.isEmpty
        ? List<ClientOrder>.from(widget.orders)
        : widget.orders.where((o) {
            final sym = (o.symbol ?? '').toLowerCase();
            final client = (o.clientCode ?? '').toLowerCase();
            return sym.contains(_query) || (_many && client.contains(_query));
          }).toList();

    if (_sortByNetDesc) {
      filtered.sort(
        (a, b) =>
            (b.netExecVal ?? 0).abs().compareTo((a.netExecVal ?? 0).abs()),
      );
    }

    return _Card(
      padding: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              spacing: 8,
              children: [
                Icon(
                  _many
                      ? Icons.people_alt_outlined
                      : Icons.receipt_long_outlined,
                  size: 18,
                  color: ColorConstants.unchangedColor,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        _many ? 'Executions by client' : 'Executions by stock',
                        style: textTheme.titleSmall?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: context.textColor,
                        ),
                      ),
                      if (_many || widget.singleClient?.isNotEmpty == true)
                        Text(
                          _many
                              ? '${widget.clientCount} clients'
                              : 'Client code ${widget.singleClient}',
                          style: textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: muted,
                          ),
                        ),
                    ],
                  ),
                ),
                _CountChip(count: filtered.length),
              ],
            ),
          ),
          if (widget.orders.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: TextField(
                        key: const Key('order_summary_search_field'),
                        controller: _searchController,
                        onChanged: (v) =>
                            setState(() => _query = v.trim().toLowerCase()),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.textColor,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: context.tapBg,
                          hintText: _many
                              ? 'Search symbol or client...'
                              : 'Search symbol...',
                          hintStyle: TextStyle(fontSize: 12, color: muted),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 16,
                            color: muted,
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 34,
                          ),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  key: const Key('order_summary_search_clear'),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 28,
                                  ),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: muted,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    key: const Key('order_summary_sort_toggle'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () =>
                        setState(() => _sortByNetDesc = !_sortByNetDesc),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _sortByNetDesc
                            ? accent.withValues(
                                alpha: context.isDark ? 0.24 : 0.14,
                              )
                            : context.tapBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _sortByNetDesc
                              ? accent
                              : context.borderSideColor.withValues(alpha: 0.45),
                          width: _sortByNetDesc ? 1.0 : 0.7,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          Icon(
                            Icons.sort_rounded,
                            size: 14,
                            color: _sortByNetDesc ? accent : muted,
                          ),
                          Text(
                            _sortByNetDesc ? 'Value' : 'A–Z',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _sortByNetDesc ? accent : muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (widget.orders.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
              child: Text(
                'No executions yet.',
                style: textTheme.bodySmall?.copyWith(color: muted),
              ),
            )
          else if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
              child: Text(
                'No matching executions.',
                style: textTheme.bodySmall?.copyWith(color: muted),
              ),
            )
          else
            for (var i = 0; i < filtered.length; i++) ...[
              Divider(height: 1, thickness: 1, color: context.dividerColor),
              Builder(
                builder: (context) {
                  final rowOrder = filtered[i];
                  final market = _findMarketForSymbol(rowOrder.symbol);
                  return _ClientOrderRow(
                    order: rowOrder,
                    showClient: _many,
                    onTap: market == null
                        ? null
                        : () => _openStockDetails(market),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}

class _ClientOrderRow extends StatelessWidget {
  const _ClientOrderRow({
    required this.order,
    required this.showClient,
    this.onTap,
  });

  final ClientOrder order;
  final bool showClient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final net = order.netExecVal ?? 0;
    final netColor = net > 0
        ? ColorConstants.upColor
        : net < 0
        ? ColorConstants.downColor
        : context.textColor;
    final buyQty = order.buyExecQty ?? 0;
    final sellQty = order.sellExecQty ?? 0;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Row(
                  spacing: 6,
                  children: [
                    Flexible(
                      child: Text(
                        order.symbol ?? '--',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: context.textColor,
                        ),
                      ),
                    ),
                    if (showClient) _ClientChip(code: order.clientCode ?? '--'),
                    if (onTap != null)
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 15,
                        color: _muted(context),
                      ),
                  ],
                ),
                if (buyQty > 0)
                  _Execution(
                    label: 'B',
                    qty: buyQty,
                    avg: order.buyAvgPx ?? 0,
                    color: ColorConstants.upColor,
                  ),
                if (sellQty > 0)
                  _Execution(
                    label: 'S',
                    qty: sellQty,
                    avg: order.sellAvgPx ?? 0,
                    color: ColorConstants.downColor,
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 4,
            children: [
              Text(
                'Net',
                style: textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: _muted(context),
                ),
              ),
              Text(
                '${net > 0 ? '+' : ''}${NumberFormatter.bdFormat(net)}',
                style: textTheme.titleSmall?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: netColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      key: ValueKey('order_summary_row_${order.symbol ?? ''}'),
      onTap: onTap,
      child: content,
    );
  }
}

// ----------------------------------------------------------------------
//  Small pieces
// ----------------------------------------------------------------------
String _orders(int count) => count == 1 ? '1 order' : '$count orders';

Color _muted(BuildContext context) => context.textColor.withValues(alpha: 0.55);

String _percent(double? value) {
  final v = value ?? 0;
  return '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2)}%';
}

/// Amount with a small "BDT" suffix; scales down rather than overflowing.
class _Amount extends StatelessWidget {
  const _Amount({required this.value, required this.fontSize, this.color});

  final double value;
  final double fontSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 4,
        children: [
          Text(
            NumberFormatter.bdFormat(value),
            style: textTheme.titleMedium?.copyWith(
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              color: color ?? context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            'BDT',
            style: textTheme.bodySmall?.copyWith(
              fontSize: (fontSize * 0.45).clamp(10, 14),
              fontWeight: FontWeight.w600,
              color: _muted(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: context.tapBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(
              label,
              maxLines: 1,
              style: textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: _muted(context),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: textTheme.titleSmall?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: context.textColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Execution extends StatelessWidget {
  const _Execution({
    required this.label,
    required this.qty,
    required this.avg,
    required this.color,
  });

  final String label;
  final int qty;
  final double avg;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      spacing: 6,
      children: [
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            label,
            style: textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
        Flexible(
          child: Text(
            '${NumberFormatter.bdFormatInt(qty)} @ '
            '${NumberFormatter.bdFormat(avg)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              fontSize: 12,
              color: context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _ClientChip extends StatelessWidget {
  const _ClientChip({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: ColorConstants.unchangedColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        code,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: ColorConstants.unchangedColor,
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: context.tapBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(fontWeight: FontWeight.w700, color: context.textColor),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 6,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _muted(context),
          ),
        ),
      ],
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.reconnecting});

  final bool reconnecting;

  @override
  Widget build(BuildContext context) {
    final color = reconnecting
        ? ColorConstants.goldenYellow
        : ColorConstants.upColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Text(
            reconnecting ? 'Reconnecting' : 'Live',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Download PDF": asks Save to device or Share, then builds the
/// house-branded report and does that.
class _PdfButton extends StatefulWidget {
  const _PdfButton({required this.data, required this.user});

  final OrderSummaryData data;
  final UserDetail? user;

  @override
  State<_PdfButton> createState() => _PdfButtonState();
}

enum _PdfAction { save, share }

class _PdfButtonState extends State<_PdfButton> {
  bool _busy = false;

  Future<void> _export() async {
    if (_busy) return;
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    final action = await showModalBottomSheet<_PdfAction>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _PdfActionSheet(),
    );
    if (action == null || !mounted) return;

    setState(() => _busy = true);
    var step = 'create';
    try {
      final file = await OrderSummaryPdfExport.build(
        data: widget.data,
        user: widget.user,
      );
      switch (action) {
        case _PdfAction.save:
          step = 'save';
          final path = await OrderSummaryPdfExport.save(file);
          if (path != null) {
            Helpers.snackBarForSuccess2(bodyText: 'Saved ${file.fileName}');
          }
        case _PdfAction.share:
          step = 'share';
          await OrderSummaryPdfExport.share(file, origin: origin);
      }
    } on MissingPluginException catch (e) {
      // A new native plugin is loaded only by a full build: stop the app
      // and `make run` again (hot reload / restart is not enough).
      printLog('order summary pdf: plugin missing ($step): $e');
      Helpers.snackbarForErorr2(bodyText: 'Could not $step the PDF.');
    } on PlatformException catch (e) {
      printLog('order summary pdf $step failed: ${e.code} ${e.message}');
      Helpers.snackbarForErorr2(
        bodyText: e.code == 'activity_not_found'
            ? 'No app found to save files. Use Share instead.'
            : 'Could not $step the PDF.',
      );
    } catch (e) {
      printLog('order summary pdf $step failed: $e');
      Helpers.snackbarForErorr2(bodyText: 'Could not $step the PDF.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            'Today, as of ${DateFormat('hh:mm a').format(DateTime.now())}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              fontSize: 12,
              color: _muted(context),
            ),
          ),
        ),
        FilledButton.tonalIcon(
          onPressed: _busy ? null : _export,
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          icon: _busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.picture_as_pdf_outlined, size: 18),
          label: Text(_busy ? 'Preparing…' : 'Download PDF'),
        ),
      ],
    );
  }
}

class _PdfActionSheet extends StatelessWidget {
  const _PdfActionSheet();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Order summary PDF',
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: context.textColor,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.download_rounded),
              title: const Text('Save to device'),
              subtitle: const Text('Downloads or Files'),
              onTap: () => Navigator.pop(context, _PdfAction.save),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share'),
              subtitle: const Text('Email, WhatsApp and more'),
              onTap: () => Navigator.pop(context, _PdfAction.share),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        spacing: 10,
        children: [
          Icon(Icons.receipt_long_outlined, size: 48, color: _muted(context)),
          Text(
            'No executions today',
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: context.textColor,
            ),
          ),
          Text(
            'Executed buy and sell orders will appear here live.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: _muted(context)),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 44,
              color: ColorConstants.downColor,
            ),
            Text(
              message.isEmpty ? 'Could not load the order summary.' : message,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: context.textColor),
            ),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
