import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/core/utils/helpers/candle_builder.dart';
import 'package:oms_shared/app/data/models/response/time_sales_model.dart';
import 'package:oms_shared/app/modules/quote/controllers/historical_volume_controller.dart';

TimeAndSalesModel _t(String tst, double? p, [int v = 10]) =>
    TimeAndSalesModel(tst: tst, p: p, v: v);

/// Candles for the Details chart: OHLCV per bucket, newest first.
void main() {
  final today = DateTime(2026, 11, 23, 14);

  test('5-minute candles: open first, close last, high/low, volume', () {
    final candles = CandleBuilder.intraday(
      [
        _t('10:01:00', 100, 5),
        _t('10:03:30', 104, 2),
        _t('10:02:00', 98, 3), // out of order in the feed
        _t('10:04:59', 101, 1),
        _t('10:05:00', 102, 7), // next bucket
      ],
      5,
      now: today,
    );

    expect(candles, hasLength(2));
    final newest = candles.first;
    expect(newest.date, DateTime(2026, 11, 23, 10, 5));
    expect([newest.open, newest.close, newest.volume], [102, 102, 7]);
    final first = candles.last;
    expect(first.date, DateTime(2026, 11, 23, 10));
    expect(first.open, 100, reason: 'earliest trade, not feed order');
    expect(first.close, 101);
    expect(first.high, 104);
    expect(first.low, 98);
    expect(first.volume, 11);
  });

  test('1H candles start on the hour', () {
    final candles = CandleBuilder.intraday(
      [_t('10:59:59', 50), _t('11:00:01', 51)],
      60,
      now: today,
    );
    expect(candles.map((c) => c.date), [
      DateTime(2026, 11, 23, 11),
      DateTime(2026, 11, 23, 10),
    ]);
  });

  test(
    'trades without a price, unreadable time or another day are skipped',
    () {
      final candles = CandleBuilder.intraday(
        [
          _t('10:00:00', null),
          _t('10:00:00', 0),
          _t('garbage', 100),
          _t('2026-11-22T10:00:00', 100), // yesterday
          _t('10:00:10', 99),
        ],
        1,
        now: today,
      );
      expect(candles.single.close, 99);
    },
  );

  test('no trades: no candles', () {
    expect(CandleBuilder.intraday(const [], 5, now: today), isEmpty);
  });

  test('daily history (oldest first) is returned newest first', () {
    CandleData day(int d, double c) => CandleData(
      x: DateTime(2026, 11, d),
      open: c,
      high: c + 1,
      low: c - 1,
      close: c,
      volume: 100,
    );
    final candles = CandleBuilder.daily([
      day(20, 10),
      day(21, 11),
      day(22, 12),
    ]);
    expect(candles.map((c) => c.close), [12, 11, 10]);
  });

  test('daily rows with no prices are skipped', () {
    final candles = CandleBuilder.daily([
      CandleData(
        x: DateTime(2026, 11, 20),
        open: 0,
        high: 0,
        low: 0,
        close: 0,
        volume: 0,
      ),
    ]);
    expect(candles, isEmpty);
  });

  test('same-second trades preserve millisecond order for accurate OHLC', () {
    final candles = CandleBuilder.intraday(
      [
        _t('10:01:00.900', 105, 3),
        _t('10:01:00.100', 100, 2),
        _t('10:01:00.500', 108, 4),
      ],
      1,
      now: today,
    );
    expect(candles, hasLength(1));
    final c = candles.single;
    expect(c.open, 100);
    expect(c.close, 105);
    expect(c.high, 108);
    expect(c.low, 100);
    expect(c.volume, 9);
  });
}
