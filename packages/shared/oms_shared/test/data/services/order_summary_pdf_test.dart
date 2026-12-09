import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/data/models/response/order_summary_model.dart';
import 'package:oms_shared/app/data/services/order_summary_pdf.dart';

ClientOrder _order(String client, String symbol, {int buy = 0, int sell = 0}) =>
    ClientOrder(
      clientCode: client,
      symbol: symbol,
      buyExecQty: buy,
      sellExecQty: sell,
      buyExecVal: buy * 40.2,
      sellExecVal: sell * 40.2,
      buyAvgPx: buy == 0 ? 0 : 40.2,
      sellAvgPx: sell == 0 ? 0 : 40.2,
      netExecVal: (sell - buy) * 40.2,
    );

OrderSummaryData _data(List<ClientOrder> orders) => OrderSummaryData(
  clientOrders: orders,
  summary: [
    Summary(side: 'BUY', orders: 1, quantity: 2, execVal: 80.4, filled: 100),
    Summary(side: 'SELL', orders: 1, quantity: 2, execVal: 80.4, filled: 10),
    Summary(
      side: 'TOTAL',
      orders: 2,
      quantity: 4,
      execVal: 160.8,
      filled: 18.18,
    ),
  ],
);

/// Words of the uncompressed PDF (the test builds with compression off;
/// the pdf package writes each word as its own `[(word)]TJ`), space-joined.
String _text(List<int> bytes) =>
    RegExp(r'\[\((.*?)\)\]TJ')
        .allMatches(latin1.decode(bytes))
        .map((m) => m[1])
        .join(' ');

bool _hasImage(List<int> bytes) =>
    latin1.decode(bytes).contains('/Subtype/Image');

void main() {
  final at = DateTime(2026, 12, 6, 14, 35);

  test('file name: house, date and time, no spaces or dots', () {
    expect(
      OrderSummaryPdf.fileName('Md. Fakhrul Islam Securities Ltd.', at),
      'Md_Fakhrul_Islam_Securities_Ltd__Order_Summary_20261206_1435.pdf',
    );
    expect(
      OrderSummaryPdf.fileName('Benemoy', at),
      'Benemoy_Order_Summary_20261206_1435.pdf',
    );
  });

  Future<List<int>> build({
    required List<ClientOrder> orders,
    String? clientCode,
    List<int>? icon,
  }) async {
    final bytes = await OrderSummaryPdf.build(
      OrderSummaryPdfInput(
        houseName: 'Benemoy Securities',
        brandColorHex: '#184A94',
        generatedAt: at,
        data: _data(orders),
        appIconPng: icon == null ? null : Uint8List.fromList(icon),
        investorName: 'Md. Example Investor',
        clientCode: clientCode,
        boId: '1201950000000123',
      ),
      compress: false,
    );
    final dir = Platform.environment['PDF_PREVIEW_DIR'];
    if (dir != null) {
      final name = '${clientCode ?? 'many'}${icon == null ? '' : '_icon'}.pdf';
      File('$dir/$name').writeAsBytesSync(bytes);
    }
    return bytes;
  }

  test('one client: a PDF with the house, account and stock list', () async {
    final icon = File('../../../apps/benemoy/assets/brand/app_icon.png')
        .readAsBytesSync();
    final bytes = await build(
      orders: [
        _order('00007', 'GHCL', sell: 2),
        _order('00007', 'BEXIMCO', buy: 2),
      ],
      clientCode: '00007',
      icon: icon,
    );
    final text = _text(bytes);

    expect(latin1.decode(bytes.take(4).toList()), '%PDF');
    expect(text, contains('Benemoy Securities'));
    expect(text, contains('Order Execution Summary'));
    expect(text, contains('06 Dec 2026, 02:35 PM'), reason: 'time at the top');
    expect(text, contains('Executions by stock'));
    expect(text, isNot(contains('Executions by client')));
    expect(_hasImage(bytes), isTrue, reason: 'app icon printed');
    expect(text, contains('0123'), reason: 'BO ID last 4');
    expect(text, isNot(contains('1201950000000123')), reason: 'BO ID masked');
  });

  test('several clients: client column, no icon falls back', () async {
    final bytes = await build(
      orders: [
        _order('00040', 'GHCL', buy: 2),
        _order('00007', 'GHCL', sell: 2),
        // Long symbol and a crore-size net: must stay on one line.
        _order('00007', 'SQURPHARMA', buy: 50000),
      ],
    );
    final text = _text(bytes);

    expect(text, contains('Executions by client'));
    expect(text, contains('2 clients'));
    expect(text, contains('00040'));
    expect(text, contains('Client:'));
    expect(text, contains('Qty:'));
    expect(text, contains('Avg:'));
    expect(text, contains('Total Qty:'));
    expect(text, contains('BUY EXECUTED'));
    expect(text, contains('SELL EXECUTED'));
    expect(text, contains('NET POSITION'));
    expect(text, contains('Cash Out'));
    expect(_hasImage(bytes), isFalse);
  });

  test('many executions paginate cleanly with repeated table header', () async {
    final many = [
      for (var i = 1; i <= 28; i++)
        _order('00007', 'STOCK$i', buy: i * 100, sell: i.isEven ? i * 50 : 0),
    ];
    final bytes = await build(orders: many, clientCode: '00007');
    final text = _text(bytes);

    expect(text, contains('Page 1 of 2'));
    expect(text, contains('Page 2 of 2'));
    expect(text, contains('STOCK28'));
    expect(text, contains('Items: 28'));
  });
}
