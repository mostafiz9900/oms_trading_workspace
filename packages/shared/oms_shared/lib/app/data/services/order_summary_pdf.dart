import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/response/order_summary_model.dart';

/// Who and what the order-summary PDF is for.
class OrderSummaryPdfInput {
  const OrderSummaryPdfInput({
    required this.houseName,
    required this.brandColorHex,
    required this.generatedAt,
    required this.data,
    this.appIconPng,
    this.investorName,
    this.clientCode,
    this.boId,
  });

  /// `AppConfig.houseName` (printed in the header and footer).
  final String houseName;

  /// House brand colour (`OMS_BRAND_PRIMARY_COLOR`, `#RRGGBB`).
  final String brandColorHex;

  /// The house app icon (`OMS_BRAND_APP_ICON_ASSET`); none = initials.
  final Uint8List? appIconPng;

  final DateTime generatedAt;
  final OrderSummaryData data;
  final String? investorName;
  final String? clientCode;
  final String? boId;
}

/// Builds the "Order Execution Summary" PDF: house header (app icon, name,
/// time), account, buy / sell / total summary and the execution list.
/// Standard PDF fonts only (Latin text: names in other scripts print as
/// they can).
abstract final class OrderSummaryPdf {
  static final _money = NumberFormat('#,##,##0.00', 'en_IN');
  static final _qty = NumberFormat('#,##,##0', 'en_IN');
  static final _dateTime = DateFormat('dd MMM yyyy, hh:mm a');
  static final _date = DateFormat('dd MMM yyyy');

  static const _up = PdfColor.fromInt(0xFF1A9E55);
  static const _down = PdfColor.fromInt(0xFFD93A50);
  static const _ink = PdfColor.fromInt(0xFF1E2433);
  static const _muted = PdfColor.fromInt(0xFF6B7280);
  static const _line = PdfColor.fromInt(0xFFE3E7EE);
  static const _zebra = PdfColor.fromInt(0xFFF6F8FB);

  /// File name, e.g. `Benemoy_Order_Summary_20261206_1435.pdf`.
  static String fileName(String houseName, DateTime at) {
    final house = houseName.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    return '${house}_Order_Summary_'
        '${DateFormat('yyyyMMdd_HHmm').format(at)}.pdf';
  }

  /// [compress] off only in tests, to read the text back.
  static Future<Uint8List> build(
    OrderSummaryPdfInput input, {
    bool compress = true,
  }) {
    final brand = _brand(input.brandColorHex);
    final orders = [...?input.data.clientOrders]
      ..sort(
        (a, b) => '${a.symbol}${a.clientCode}'.compareTo(
          '${b.symbol}${b.clientCode}',
        ),
      );
    final manyClients =
        orders.map((o) => o.clientCode).whereType<String>().toSet().length > 1;

    final doc = pw.Document(
      compress: compress,
      title: 'Order Execution Summary',
      author: input.houseName,
      creator: '${input.houseName} app',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Text(
                  '${input.houseName}  |  Order Execution Summary',
                  style: const pw.TextStyle(fontSize: 8, color: _muted),
                ),
              ),
        footer: (context) => _footer(context, input),
        build: (context) => [
          _header(input, brand),
          pw.SizedBox(height: 16),
          _account(input, orders, manyClients),
          pw.SizedBox(height: 18),
          _sectionTitle('Summary', brand),
          pw.SizedBox(height: 6),
          _summaryTable(input.data, brand),
          pw.SizedBox(height: 20),
          _sectionTitle(
            manyClients ? 'Executions by client' : 'Executions by stock',
            brand,
          ),
          pw.SizedBox(height: 6),
          if (orders.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 12),
              child: pw.Text(
                'No executions today.',
                style: const pw.TextStyle(fontSize: 10, color: _muted),
              ),
            )
          else
            _executionsTable(orders, manyClients, brand),
          pw.SizedBox(height: 14),
          pw.Text(
            'Net = sell value - buy value (positive: cash in). Executed '
            'trades of the trading day, as received live at the time above. '
            'For information only; this is not a contract note.',
            style: const pw.TextStyle(fontSize: 7.5, color: _muted),
          ),
        ],
      ),
    );
    return doc.save();
  }

  // --------------------------------------------------------------------
  static pw.Widget _header(OrderSummaryPdfInput input, PdfColor brand) {
    final icon = input.appIconPng;
    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: brand,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Container(
            width: 44,
            height: 44,
            padding: const pw.EdgeInsets.all(4),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: icon != null
                ? pw.Image(pw.MemoryImage(icon), fit: pw.BoxFit.contain)
                : pw.Center(
                    child: pw.Text(
                      _initials(input.houseName),
                      style: pw.TextStyle(
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                        color: brand,
                      ),
                    ),
                  ),
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  input.houseName,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Order Execution Summary',
                  style: const pw.TextStyle(
                    fontSize: 10.5,
                    color: PdfColors.white,
                  ),
                ),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'Trading date',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.white),
              ),
              pw.Text(
                _date.format(input.generatedAt),
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Generated ${_dateTime.format(input.generatedAt)}',
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.white),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _account(
    OrderSummaryPdfInput input,
    List<ClientOrder> orders,
    bool manyClients,
  ) {
    final clientCode = manyClients
        ? '${orders.map((o) => o.clientCode).toSet().length} clients'
        : (input.clientCode?.isNotEmpty == true
              ? input.clientCode!
              : (orders.isEmpty ? '--' : orders.first.clientCode ?? '--'));
    final fields = <(String, String)>[
      if (input.investorName?.trim().isNotEmpty == true)
        ('Account name', input.investorName!.trim()),
      (manyClients ? 'Clients' : 'Client code', clientCode),
      if (!manyClients && input.boId?.trim().isNotEmpty == true)
        ('BO ID', _maskBo(input.boId!.trim())),
      ('Executions', '${orders.length}'),
    ];
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _line),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Row(
        children: [
          for (final (label, value) in fields)
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    label,
                    style: const pw.TextStyle(fontSize: 8, color: _muted),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    value,
                    maxLines: 1,
                    style: pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static pw.Widget _summaryTable(OrderSummaryData data, PdfColor brand) {
    Summary? side(String name) =>
        data.summary?.where((s) => s.side?.toUpperCase() == name).firstOrNull;
    final rows = [
      ('Buy', side('BUY'), _up),
      ('Sell', side('SELL'), _down),
      ('Total', side('TOTAL'), _ink),
    ];
    return pw.Table(
      border: pw.TableBorder(
        horizontalInside: const pw.BorderSide(color: _line, width: 0.6),
        bottom: const pw.BorderSide(color: _line, width: 0.6),
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.4),
        1: pw.FlexColumnWidth(1),
        2: pw.FlexColumnWidth(1.2),
        3: pw.FlexColumnWidth(1.8),
        4: pw.FlexColumnWidth(1),
      },
      children: [
        _headRow(const [
          'Side',
          'Orders',
          'Quantity',
          'Executed value (BDT)',
          'Filled',
        ], brand),
        for (final (label, s, color) in rows)
          pw.TableRow(
            decoration: label == 'Total'
                ? const pw.BoxDecoration(color: _zebra)
                : null,
            children: [
              _cell(label, bold: true, color: color),
              _cell('${s?.orders ?? 0}', right: true, bold: label == 'Total'),
              _cell(
                _qty.format(s?.quantity ?? 0),
                right: true,
                bold: label == 'Total',
              ),
              _cell(
                _money.format(s?.execVal ?? 0),
                right: true,
                bold: label == 'Total',
              ),
              _cell(_percent(s?.filled), right: true, bold: label == 'Total'),
            ],
          ),
      ],
    );
  }

  static pw.Widget _executionsTable(
    List<ClientOrder> orders,
    bool manyClients,
    PdfColor brand,
  ) {
    var buyQty = 0, sellQty = 0;
    var buyVal = 0.0, sellVal = 0.0, net = 0.0;
    for (final o in orders) {
      buyQty += o.buyExecQty ?? 0;
      sellQty += o.sellExecQty ?? 0;
      buyVal += o.buyExecVal ?? 0;
      sellVal += o.sellExecVal ?? 0;
      net += o.netExecVal ?? 0;
    }
    final headers = [
      '#',
      'Symbol',
      if (manyClients) 'Client',
      'Buy qty',
      'Buy avg',
      'Buy value',
      'Sell qty',
      'Sell avg',
      'Sell value',
      'Net (BDT)',
    ];
    // Room for a 10-letter symbol and a crore-size net on one line.
    const flex = {
      '#': 0.4,
      'Symbol': 1.5,
      'Client': 0.8,
      'Buy qty': 0.8,
      'Buy avg': 0.85,
      'Buy value': 1.35,
      'Sell qty': 0.8,
      'Sell avg': 0.85,
      'Sell value': 1.35,
      'Net (BDT)': 1.6,
    };
    final widths = <int, pw.TableColumnWidth>{
      for (var i = 0; i < headers.length; i++)
        i: pw.FlexColumnWidth(flex[headers[i]]!),
    };

    return pw.Table(
      border: pw.TableBorder(
        horizontalInside: const pw.BorderSide(color: _line, width: 0.6),
        bottom: const pw.BorderSide(color: _line, width: 0.6),
      ),
      columnWidths: widths,
      children: [
        _headRow(headers, brand),
        for (var i = 0; i < orders.length; i++)
          _executionRow(i, orders[i], manyClients),
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _zebra),
          children: [
            _cell(''),
            _cell('Total', bold: true),
            if (manyClients) _cell(''),
            _cell(_qty.format(buyQty), right: true, bold: true),
            _cell(''),
            _cell(_money.format(buyVal), right: true, bold: true),
            _cell(_qty.format(sellQty), right: true, bold: true),
            _cell(''),
            _cell(_money.format(sellVal), right: true, bold: true),
            _cell(
              _signed(net),
              right: true,
              bold: true,
              color: net > 0 ? _up : (net < 0 ? _down : _ink),
            ),
          ],
        ),
      ],
    );
  }

  static pw.TableRow _executionRow(int i, ClientOrder o, bool manyClients) {
    final net = o.netExecVal ?? 0;
    final buyQty = o.buyExecQty ?? 0;
    final sellQty = o.sellExecQty ?? 0;
    return pw.TableRow(
      decoration: i.isOdd ? const pw.BoxDecoration(color: _zebra) : null,
      children: [
        _cell('${i + 1}', color: _muted),
        _cell(o.symbol ?? '--', bold: true),
        if (manyClients) _cell(o.clientCode ?? '--'),
        _cell(buyQty == 0 ? '-' : _qty.format(buyQty), right: true),
        _cell(buyQty == 0 ? '-' : _money.format(o.buyAvgPx ?? 0), right: true),
        _cell(
          buyQty == 0 ? '-' : _money.format(o.buyExecVal ?? 0),
          right: true,
        ),
        _cell(sellQty == 0 ? '-' : _qty.format(sellQty), right: true),
        _cell(
          sellQty == 0 ? '-' : _money.format(o.sellAvgPx ?? 0),
          right: true,
        ),
        _cell(
          sellQty == 0 ? '-' : _money.format(o.sellExecVal ?? 0),
          right: true,
        ),
        _cell(
          _signed(net),
          right: true,
          bold: true,
          color: net > 0 ? _up : (net < 0 ? _down : _ink),
        ),
      ],
    );
  }

  static pw.Widget _footer(pw.Context context, OrderSummaryPdfInput input) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _line, width: 0.6)),
      ),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(
              'Generated by the ${input.houseName} app on '
              '${_dateTime.format(input.generatedAt)}',
              style: const pw.TextStyle(fontSize: 7.5, color: _muted),
            ),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 7.5, color: _muted),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------
  static pw.Widget _sectionTitle(String text, PdfColor brand) => pw.Row(
    children: [
      pw.Container(width: 3, height: 12, color: brand),
      pw.SizedBox(width: 6),
      pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 11.5,
          fontWeight: pw.FontWeight.bold,
          color: _ink,
        ),
      ),
    ],
  );

  static pw.TableRow _headRow(
    List<String> titles,
    PdfColor brand,
  ) => pw.TableRow(
    decoration: pw.BoxDecoration(color: brand),
    children: [
      for (var i = 0; i < titles.length; i++)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          child: pw.Text(
            titles[i],
            textAlign: i <= 1 || titles[i] == 'Client' || titles[i] == 'Side'
                ? pw.TextAlign.left
                : pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
    ],
  );

  static pw.Widget _cell(
    String text, {
    bool right = false,
    bool bold = false,
    PdfColor color = _ink,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
    child: pw.Text(
      text,
      textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
      style: pw.TextStyle(
        fontSize: 8.5,
        color: color,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    ),
  );

  static PdfColor _brand(String hex) {
    final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return value == null
        ? const PdfColor.fromInt(0xFF184A94)
        : PdfColor.fromInt(0xFF000000 | value);
  }

  static String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(2).map((w) => w[0].toUpperCase()).join();
  }

  /// BO ID with only the last 4 digits shown.
  static String _maskBo(String bo) => bo.length <= 4
      ? bo
      : '${'*' * (bo.length - 4)}${bo.substring(bo.length - 4)}';

  static String _signed(double v) => '${v > 0 ? '+' : ''}${_money.format(v)}';

  static String _percent(double? value) {
    final v = value ?? 0;
    return '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2)}%';
  }
}
