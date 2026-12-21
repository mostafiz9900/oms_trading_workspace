import 'package:candlesticks/candlesticks.dart';

import '../../../data/models/response/time_sales_model.dart';
import '../../../modules/quote/controllers/historical_volume_controller.dart';

/// Builds OHLCV candles for the Details chart, newest first (index 0), as
/// the candlesticks package expects.
class CandleBuilder {
  CandleBuilder._();

  /// Today's trades (time & sales) grouped into [minutes]-long candles.
  /// Trades without a price, or from another day, are skipped.
  static List<Candle> intraday(
    List<TimeAndSalesModel> trades,
    int minutes, {
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final buckets = <int, _Bucket>{};
    // Keep original index alongside timestamp so equal-millisecond trades stay
    // deterministic across Dart's non-stable List.sort().
    final ordered = <(DateTime, int, TimeAndSalesModel)>[];
    for (var i = 0; i < trades.length; i++) {
      final trade = trades[i];
      final price = trade.p;
      if (price == null || price <= 0) continue;
      final time = parseTradeTime(trade.tst, today);
      if (time == null ||
          time.year != today.year ||
          time.month != today.month ||
          time.day != today.day) {
        continue;
      }
      ordered.add((time, i, trade));
    }
    ordered.sort((a, b) {
      final cmp = a.$1.compareTo(b.$1);
      return cmp != 0 ? cmp : a.$2.compareTo(b.$2);
    });

    for (final (time, _, trade) in ordered) {
      final start = bucketStart(time, minutes);
      final key = start.millisecondsSinceEpoch;
      final price = trade.p!;
      final volume = (trade.v ?? 0).toDouble();
      final bucket = buckets[key];
      if (bucket == null) {
        buckets[key] = _Bucket(start, price, volume);
      } else {
        bucket.add(price, volume);
      }
    }
    final keys = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
    return [for (final key in keys) buckets[key]!.toCandle()];
  }

  /// Daily history (oldest first, as the price table loads it).
  static List<Candle> daily(List<CandleData> history) => [
    for (final day in history.reversed)
      if (day.high > 0 && day.low > 0)
        Candle(
          date: day.x,
          open: day.open,
          high: day.high,
          low: day.low,
          close: day.close,
          volume: day.volume,
        ),
  ];

  /// `HH:mm:ss(.fff)` (today) or an ISO date-time. Null when unreadable.
  static DateTime? parseTradeTime(String? tst, DateTime today) {
    if (tst == null || tst.trim().isEmpty) return null;
    final value = tst.trim();
    if (value.contains('-') || value.contains('T')) {
      return DateTime.tryParse(value)?.toLocal();
    }
    final dotParts = value.split('.');
    final parts = dotParts.first.split(':');
    final h = int.tryParse(parts[0]);
    if (h == null) return null;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final s = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
    var ms = 0;
    if (dotParts.length > 1) {
      final frac = dotParts[1].replaceAll(RegExp(r'[^0-9]'), '');
      if (frac.isNotEmpty) {
        final normalized = frac.length >= 3
            ? frac.substring(0, 3)
            : frac.padRight(3, '0');
        ms = int.tryParse(normalized) ?? 0;
      }
    }
    return DateTime(today.year, today.month, today.day, h, m, s, ms);
  }

  static DateTime bucketStart(DateTime time, int minutes) {
    if (minutes >= 60) {
      return DateTime(time.year, time.month, time.day, time.hour);
    }
    final minute = (time.minute ~/ minutes) * minutes;
    return DateTime(time.year, time.month, time.day, time.hour, minute);
  }
}

class _Bucket {
  _Bucket(this.start, double price, this.volume)
    : open = price,
      high = price,
      low = price,
      close = price;

  final DateTime start;
  final double open;
  double high;
  double low;
  double close;
  double volume;

  void add(double price, double tradeVolume) {
    if (price > high) high = price;
    if (price < low) low = price;
    close = price;
    volume += tradeVolume;
  }

  Candle toCandle() => Candle(
    date: start,
    open: open,
    high: high,
    low: low,
    close: close,
    volume: volume,
  );
}
