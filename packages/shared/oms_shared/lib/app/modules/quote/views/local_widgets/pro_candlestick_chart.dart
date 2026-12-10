import 'package:candlesticks/candlesticks.dart';
import 'package:flutter/services.dart';
import 'package:getxify/getxify.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/candle_builder.dart';
import '../../../../data/models/market_identifier.dart';
import '../../../../data/services/storage_service.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../controllers/historical_volume_controller.dart';
import 'quote_ui_helper.dart';

/// Details → Chart: interactive OHLCV candlestick chart (candlesticks
/// package): pinch / buttons to zoom, drag to scroll, long-press crosshair
/// with OHLC, volume pane, last-price line. Intraday candles come from
/// today's time & sales (live), 1D from the daily price history.
class ProCandlestickChart extends StatefulWidget {
  const ProCandlestickChart({super.key});

  static const Color bullColor = Color(0xFF089981);
  static const Color bearColor = Color(0xFFF23645);

  /// Timeframe label → candle length in minutes (0 = daily).
  static const timeframes = <String, int>{
    '1m': 1,
    '5m': 5,
    '15m': 15,
    '30m': 30,
    '1H': 60,
    '1D': 0,
  };

  @override
  State<ProCandlestickChart> createState() => _ProCandlestickChartState();
}

class _ProCandlestickChartState extends State<ProCandlestickChart> {
  final _controller = CandlesticksController();

  /// Last chosen timeframe is remembered (this phone).
  static const _timeframeKey = 'details_chart_timeframe';
  String _timeframe = _savedTimeframe();

  static String _savedTimeframe() {
    final saved = StorageService.readSync<String>(_timeframeKey);
    return ProCandlestickChart.timeframes.containsKey(saved) ? saved! : '1m';
  }

  bool get _isDaily => ProCandlestickChart.timeframes[_timeframe] == 0;

  /// 1m is drawn as a price line; the other timeframes as candles.
  bool get _isLine => _timeframe == '1m';

  /// Zoom / pan of the 1m line chart (toolbar buttons drive it too).
  final _lineZoom = ZoomPanBehavior(
    enablePinching: true,
    enablePanning: true,
    zoomMode: ZoomMode.x,
  );

  /// The user scrolled back into history: offer a way back to now.
  bool _awayFromLatest = false;

  /// Tracks the active instrument so switching stocks resets scroll & pill.
  MarketIdentifier? _lastOrderBook;

  /// Memoized candles so unrelated rebuilds (e.g. `_awayFromLatest` toggle) do
  /// not re-parse or re-sort up to 2,500 trades on the UI thread.
  Object? _cachedCandlesKey;
  List<Candle> _cachedCandles = const [];

  /// Candle width the chart starts with (package default).
  static const _defaultCandleWidth = 6.0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onViewport);
    if (_isDaily) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureDailyHistoryLoaded();
      });
    }
  }

  void _ensureDailyHistoryLoaded() {
    if (!Get.isRegistered<HomeController>() ||
        !Get.isRegistered<HistoricalVolumeController>()) {
      return;
    }
    final market = Get.find<HomeController>().marketData;
    final orderBook = market.orderBook;
    final fln = market.filterName?.trim();
    final ticker = (fln != null && fln.isNotEmpty)
        ? fln
        : (market.shortName?.trim() ?? '');
    if (orderBook == null || ticker.isEmpty) return;
    Get.find<HistoricalVolumeController>().ensureLoadedFor(ticker, orderBook);
  }

  void _onViewport() {
    final away = _controller.value.scrollIndex > 3;
    if (away != _awayFromLatest && mounted) {
      setState(() => _awayFromLatest = away);
    }
  }

  void _goToLatest() => _controller.animateTo(0);

  void _resetView() {
    if (_isLine) {
      _lineZoom.reset();
      return;
    }
    _controller.setZoom(_defaultCandleWidth);
    _controller.animateTo(0);
  }

  @override
  void dispose() {
    _controller.removeListener(_onViewport);
    _controller.dispose();
    super.dispose();
  }

  void _select(String timeframe) {
    if (timeframe == _timeframe) return;
    HapticFeedback.selectionClick();
    setState(() {
      _timeframe = timeframe;
      _awayFromLatest = false;
      _cachedCandlesKey = null;
    });
    StorageService.save(_timeframeKey, timeframe);
    if (_isDaily) {
      _ensureDailyHistoryLoaded();
    }
    // New series: start at the newest candle.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.jumpToCandle(0);
    });
  }

  void _syncInstrumentChange(MarketIdentifier? orderBook) {
    if (_lastOrderBook == orderBook) return;
    final hadPrevious = _lastOrderBook != null;
    _lastOrderBook = orderBook;
    if (!hadPrevious) return;
    _awayFromLatest = false;
    _cachedCandlesKey = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_isLine) {
        _lineZoom.reset();
      } else {
        _controller.jumpToCandle(0);
      }
      if (_isDaily) {
        _ensureDailyHistoryLoaded();
      }
    });
  }

  List<Candle> _memoizedCandles(
    HomeController home,
    HistoricalVolumeController? history,
  ) {
    final orderBook = home.marketData.orderBook;
    if (_isDaily) {
      final hist = history?.chartData ?? const <CandleData>[];
      final key = (
        _timeframe,
        orderBook,
        hist.length,
        hist.isEmpty ? null : hist.first.x,
        hist.isEmpty ? null : hist.last.x,
        hist.isEmpty ? null : hist.last.close,
      );
      if (_cachedCandlesKey != key) {
        _cachedCandles = CandleBuilder.daily(hist);
        _cachedCandlesKey = key;
      }
      return _cachedCandles;
    }

    final trades = home.shownMarket.timeAndSales;
    final key = (
      _timeframe,
      orderBook,
      trades.length,
      trades.isEmpty ? null : trades.first.tst,
      trades.isEmpty ? null : trades.first.p,
      trades.isEmpty ? null : trades.first.v,
      trades.isEmpty ? null : trades.last.tst,
    );
    if (_cachedCandlesKey != key) {
      _cachedCandles = CandleBuilder.intraday(
        trades,
        ProCandlestickChart.timeframes[_timeframe]!,
      );
      _cachedCandlesKey = key;
    }
    return _cachedCandles;
  }

  @override
  Widget build(BuildContext context) {
    // Fixed chart height inside a scroll view (like the previous chart): the
    // Details header collapses on scroll, so the space for this tab keeps
    // changing; filling it overflowed the toolbar / candle panes.
    final height = (MediaQuery.sizeOf(context).height * 0.55).clamp(
      320.0,
      560.0,
    );
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: SizedBox(height: height + 48, child: _content()),
    );
  }

  Widget _content() {
    return Column(
      children: [
        _Toolbar(
          selected: _timeframe,
          onSelect: _select,
          onZoomIn: () =>
              _isLine ? _lineZoom.zoomIn() : _controller.zoomBy(1.25),
          onZoomOut: () =>
              _isLine ? _lineZoom.zoomOut() : _controller.zoomBy(0.8),
          onReset: _resetView,
        ),
        Expanded(
          child: VisibleGetBuilder<HomeController>(
            id: 'selectedInstrument',
            builder: (home) {
              _syncInstrumentChange(home.marketData.orderBook);
              // Split daily vs intraday subscriptions so 500ms intraday ticks
              // never rebuild the 1D historical chart and offstage tabs stay idle.
              if (_isDaily) {
                return VisibleGetBuilder<HistoricalVolumeController>(
                  builder: (history) => _chart(context, home, history),
                );
              }
              return VisibleGetBuilder<HomeController>(
                id: 'timeAndSales',
                builder: (liveHome) => _chart(context, liveHome, null),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _chart(
    BuildContext context,
    HomeController home,
    HistoricalVolumeController? history,
  ) {
    final candles = _memoizedCandles(home, history);

    if (candles.isEmpty) {
      if (_isDaily && (history?.isLoading ?? false)) {
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));
      }
      if (_isDaily && (history?.errorMessage.isNotEmpty ?? false)) {
        return _EmptyState(
          message: 'Could not load price history.',
          onRetry: () => history!.refreshData(),
        );
      }
      return _EmptyState(
        message: _isDaily
            ? 'No price history for this stock yet.'
            : 'No trades today yet. Candles appear with the first trade.',
      );
    }

    final double? intradayRef = !_isDaily ? home.marketData.reference : null;

    // The package needs at least 2 candles (asserts with 1): e.g. the first
    // trades of the day, or the first hour on 1H.
    if (_isLine && candles.length > 1) {
      return Column(
        children: [
          _PriceHeader(
            candles: candles,
            timeframe: _timeframe,
            live: true,
            referencePrice: intradayRef,
          ),
          Expanded(
            child: RepaintBoundary(
              child: _PriceLineChart(
                key: ValueKey('price_line_${home.marketData.orderBook}'),
                candles: candles,
                zoom: _lineZoom,
                referencePrice: intradayRef,
              ),
            ),
          ),
        ],
      );
    }

    if (candles.length == 1) {
      final c = candles.single;
      return _EmptyState(
        message:
            'One candle so far (more appear as trades come in).\n'
            'O ${c.open.toStringAsFixed(2)}  H ${c.high.toStringAsFixed(2)}  '
            'L ${c.low.toStringAsFixed(2)}  C ${c.close.toStringAsFixed(2)}  '
            'Vol ${c.volume.toStringAsFixed(0)}',
      );
    }

    return Column(
      children: [
        _PriceHeader(
          candles: candles,
          timeframe: _timeframe,
          live: !_isDaily,
          referencePrice: intradayRef,
        ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: Candlesticks(
                    key: ValueKey('$_timeframe:${home.marketData.orderBook}'),
                    candles: candles,
                    controller: _controller,
                    style: _style(context),
                  ),
                ),
              ),
              if (_awayFromLatest)
                Positioned(
                  right: 72, // clear of the price axis
                  bottom: 36, // above the time axis
                  child: _LatestPill(onTap: _goToLatest),
                ),
            ],
          ),
        ),
      ],
    );
  }

  CandleSticksStyle _style(BuildContext context) {
    const bull = ProCandlestickChart.bullColor;
    const bear = ProCandlestickChart.bearColor;
    return context.isDark
        ? CandleSticksStyle.dark(
            chartBackgroundColor: context.bgColor,
            candleBullColor: bull,
            candleBearColor: bear,
            volumeBullColor: bull.withAlpha(110),
            volumeBearColor: bear.withAlpha(110),
            ohlcInfoBullColor: bull,
            ohlcInfoBearColor: bear,
            priceIndicatorBullBackgroundColor: bull,
            priceIndicatorBearBackgroundColor: bear,
          )
        : CandleSticksStyle.light(
            chartBackgroundColor: context.bgColor,
            candleBullColor: bull,
            candleBearColor: bear,
            volumeBullColor: bull.withAlpha(110),
            volumeBearColor: bear.withAlpha(110),
            ohlcInfoBullColor: bull,
            ohlcInfoBearColor: bear,
            priceIndicatorBullBackgroundColor: bull,
            priceIndicatorBearBackgroundColor: bear,
          );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.selected,
    required this.onSelect,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onReset,
  });

  final String selected;
  final ValueChanged<String> onSelect;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final accent = context.buttonColor;
    final iconColor = context.textColor.withValues(alpha: 0.78);
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  for (final label in ProCandlestickChart.timeframes.keys)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        key: ValueKey('tf_$label'),
                        label: Text(label),
                        selected: label == selected,
                        onSelected: (_) => onSelect(label),
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        selectedColor: accent,
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: label == selected
                              ? Colors.white
                              : context.textColor,
                        ),
                        side: BorderSide(color: context.dividerColor),
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Zoom out',
            visualDensity: VisualDensity.compact,
            color: iconColor,
            icon: const Icon(Icons.zoom_out, size: 20),
            onPressed: onZoomOut,
          ),
          IconButton(
            tooltip: 'Zoom in',
            visualDensity: VisualDensity.compact,
            color: iconColor,
            icon: const Icon(Icons.zoom_in, size: 20),
            onPressed: onZoomIn,
          ),
          IconButton(
            key: const ValueKey('chart_reset'),
            tooltip: 'Reset view',
            visualDensity: VisualDensity.compact,
            color: iconColor,
            icon: const Icon(Icons.fit_screen, size: 20),
            onPressed: onReset,
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.textColor, fontSize: 13),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('chart_retry'),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Last price, change vs YCP (intraday) or chart period (1D), and range H / L.
class _PriceHeader extends StatelessWidget {
  const _PriceHeader({
    required this.candles,
    required this.timeframe,
    this.live = false,
    this.referencePrice,
  });

  /// Newest first.
  final List<Candle> candles;
  final String timeframe;

  /// Intraday: live from time & sales (shows the newest candle's time).
  final bool live;

  /// Optional YCP / previous close used on intraday timeframes so the chart
  /// header's change & color match the top Quote header.
  final double? referencePrice;

  @override
  Widget build(BuildContext context) {
    final last = candles.first.close;
    final at = candles.first.date;
    final time =
        '${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';
    final double baseline =
        (referencePrice != null && referencePrice!.isFinite && referencePrice! > 0)
        ? referencePrice!
        : candles.last.open;
    final change = last - baseline;
    final percent = baseline == 0 ? 0.0 : change / baseline * 100;
    final up = change >= 0;
    final color = up
        ? ProCandlestickChart.bullColor
        : ProCandlestickChart.bearColor;
    var high = candles.first.high;
    var low = candles.first.low;
    for (final c in candles) {
      if (c.high > high) high = c.high;
      if (c.low < low) low = c.low;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            last.toStringAsFixed(2),
            key: const ValueKey('chart_last_price'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '${up ? '+' : ''}${change.toStringAsFixed(2)} '
              '(${up ? '+' : ''}${percent.toStringAsFixed(2)}%)',
              key: const ValueKey('chart_change'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (live) ...[const SizedBox(width: 8), _LiveBadge(time: time)],
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'H ${high.toStringAsFixed(2)}  L ${low.toStringAsFixed(2)}  '
              '· $timeframe',
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: QuoteUIHelper.labelColor(context),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Back to the newest candle after scrolling into history.
class _LatestPill extends StatelessWidget {
  const _LatestPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    key: const ValueKey('chart_latest'),
    color: context.buttonColor,
    borderRadius: BorderRadius.circular(16),
    elevation: 2,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Latest',
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(width: 2),
            Icon(
              Icons.keyboard_double_arrow_right,
              size: 16,
              color: Colors.white,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Green dot + time of the newest candle: the chart follows live trades.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.time});

  final String time;

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('chart_live'),
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 6,
        height: 6,
        decoration: const BoxDecoration(
          color: ProCandlestickChart.bullColor,
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 4),
      Text(
        'LIVE $time',
        style: TextStyle(
          fontSize: 10,
          color: QuoteUIHelper.labelColor(context),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

/// 1m view: today's 1-minute closes as a filled line (green when up vs YCP /
/// open, red when down), optional YCP dashed reference line, price axis on the
/// right with 2 decimals, memoized single-tap trackball, pinch / pan.
class _PriceLineChart extends StatefulWidget {
  const _PriceLineChart({
    super.key,
    required this.candles,
    required this.zoom,
    this.referencePrice,
  });

  /// Newest first.
  final List<Candle> candles;
  final ZoomPanBehavior zoom;
  final double? referencePrice;

  @override
  State<_PriceLineChart> createState() => _PriceLineChartState();
}

class _PriceLineChartState extends State<_PriceLineChart> {
  late final TrackballBehavior _trackball;
  late List<Candle> _points;

  @override
  void initState() {
    super.initState();
    _points = widget.candles.reversed.toList(growable: false);
    _trackball = TrackballBehavior(
      enable: true,
      activationMode: ActivationMode.singleTap,
      hideDelay: 2500,
      lineDashArray: const <double>[3, 3],
      tooltipSettings: const InteractiveTooltip(
        format: 'point.x  ৳point.y',
        decimalPlaces: 2,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _PriceLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.candles, widget.candles)) {
      _points = widget.candles.reversed.toList(growable: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = widget.referencePrice;
    final hasRef = ref != null && ref.isFinite && ref > 0;
    final baseline = hasRef ? ref : _points.first.open;
    final up = _points.last.close >= baseline;
    final color = up
        ? ProCandlestickChart.bullColor
        : ProCandlestickChart.bearColor;
    final labelColor = QuoteUIHelper.labelColor(context);
    final axisText = TextStyle(
      fontSize: 10,
      color: labelColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return SfCartesianChart(
      key: const ValueKey('chart_line'),
      margin: const EdgeInsets.fromLTRB(4, 4, 0, 4),
      plotAreaBorderWidth: 0,
      zoomPanBehavior: widget.zoom,
      trackballBehavior: _trackball,
      primaryXAxis: DateTimeAxis(
        dateFormat: DateFormat.Hm(),
        intervalType: DateTimeIntervalType.minutes,
        majorGridLines: const MajorGridLines(width: 0),
        labelStyle: axisText,
      ),
      primaryYAxis: NumericAxis(
        opposedPosition: true,
        numberFormat: NumberFormat('0.00'),
        majorGridLines: MajorGridLines(
          width: 0.5,
          color: context.dividerColor.withValues(alpha: 0.55),
        ),
        labelStyle: axisText,
        rangePadding: ChartRangePadding.additional,
        plotBands: hasRef
            ? <PlotBand>[
                PlotBand(
                  start: ref,
                  end: ref,
                  borderWidth: 1,
                  borderColor: labelColor.withValues(alpha: 0.8),
                  dashArray: const <double>[4, 4],
                  text: 'YCP ${ref.toStringAsFixed(2)}',
                  horizontalTextAlignment: TextAnchor.start,
                  verticalTextAlignment: TextAnchor.start,
                  textStyle: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: labelColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ]
            : const <PlotBand>[],
      ),
      series: <CartesianSeries<Candle, DateTime>>[
        AreaSeries<Candle, DateTime>(
          dataSource: _points,
          xValueMapper: (c, _) => c.date,
          yValueMapper: (c, _) => c.close,
          borderColor: color,
          borderWidth: 1.6,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withAlpha(70), color.withAlpha(0)],
          ),
          animationDuration: 0,
        ),
      ],
    );
  }
}
