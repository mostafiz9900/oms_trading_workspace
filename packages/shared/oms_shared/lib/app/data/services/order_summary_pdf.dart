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

/// Builds the "Order Execution Summary" PDF: branded header, account metadata,
/// executive KPI cards, summary table, and a clean execution table with
/// data-type-proportioned columns and label-value cells.
/// Standard PDF fonts only (Latin text: names in other scripts print as
/// they can).
abstract final class OrderSummaryPdf {
  static final _money = NumberFormat('#,##,##0.00', 'en_IN');
  static final _qty = NumberFormat('#,##,##0', 'en_IN');
  static final _dateTime = DateFormat('dd MMM yyyy, hh:mm a');
  static final _date = DateFormat('dd MMM yyyy');

  static const _up = PdfColor.fromInt(0xFF15803D);
  static const _upSoft = PdfColor.fromInt(0xFFECFDF3);
  static const _down = PdfColor.fromInt(0xFFBE123C);
  static const _downSoft = PdfColor.fromInt(0xFFFFF1F2);
  static const _ink = PdfColor.fromInt(0xFF111827);
  static const _subInk = PdfColor.fromInt(0xFF374151);
  static const _muted = PdfColor.fromInt(0xFF6B7280);
  static const _line = PdfColor.fromInt(0xFFDCE3EC);
  static const _softLine = PdfColor.fromInt(0xFFEDF1F7);
  static const _surface = PdfColor.fromInt(0xFFF8FAFC);
  static const _zebra = PdfColor.fromInt(0xFFF4F7FB);
  static const _totalBg = PdfColor.fromInt(0xFFEEF3FA);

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
        margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 26),
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 10),
                padding: const pw.EdgeInsets.only(bottom: 5),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: _line, width: 0.6),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      '${input.houseName}  |  Order Execution Summary',
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: _subInk,
                      ),
                    ),
                    pw.Text(
                      'Trading Date: ${_date.format(input.generatedAt)}',
                      style: const pw.TextStyle(fontSize: 8, color: _muted),
                    ),
                  ],
                ),
              ),
        footer: (context) => _footer(context, input),
        build: (context) => [
          _header(input, brand),
          pw.SizedBox(height: 12),
          _account(input, orders, manyClients),
          pw.SizedBox(height: 14),
          _kpiStrip(input.data, orders, brand),
          pw.SizedBox(height: 16),
          _sectionTitle('Order Summary', brand, badge: 'BDT'),
          pw.SizedBox(height: 6),
          _summaryTable(input.data, brand),
          pw.SizedBox(height: 18),
          _sectionTitle(
            manyClients ? 'Executions by client' : 'Executions by stock',
            brand,
            badge:
                '${orders.length} ${orders.length == 1 ? 'record' : 'records'}',
          ),
          pw.SizedBox(height: 6),
          if (orders.isEmpty)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 16,
              ),
              decoration: pw.BoxDecoration(
                color: _surface,
                border: pw.Border.all(color: _line, width: 0.7),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Center(
                child: pw.Text(
                  'No executions recorded for this trading day.',
                  style: const pw.TextStyle(fontSize: 9.5, color: _muted),
                ),
              ),
            )
          else
            _executionsTable(orders, manyClients, brand),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: pw.BoxDecoration(
              color: _surface,
              border: pw.Border.all(color: _softLine, width: 0.6),
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Text(
              'Note: Net = Sell Value - Buy Value (+ Cash In / - Cash Out). '
              'Executed trades of the trading day, as received live at the '
              'time above. For information only; this is not an official '
              'contract note.',
              style: const pw.TextStyle(
                fontSize: 7.5,
                color: _muted,
                lineSpacing: 1.8,
              ),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  // --------------------------------------------------------------------
  // Header Banner
  // --------------------------------------------------------------------
  static pw.Widget _header(OrderSummaryPdfInput input, PdfColor brand) {
    final icon = input.appIconPng;
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
                    fontSize: 15.5,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'Order Execution Summary',
                  style: const pw.TextStyle(
                    fontSize: 10,
                    color: PdfColor.fromInt(0xFFE5ECF6),
                  ),
                ),
              ],
            ),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0x26FFFFFF),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                _headerMeta('Trading Date:', _date.format(input.generatedAt)),
                pw.SizedBox(height: 3),
                _headerMeta('Generated:', _dateTime.format(input.generatedAt)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _headerMeta(String label, String value) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Text(
        '$label ',
        style: const pw.TextStyle(
          fontSize: 7.5,
          color: PdfColor.fromInt(0xFFD6E2F5),
        ),
      ),
      pw.Text(
        value,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.white,
        ),
      ),
    ],
  );

  // --------------------------------------------------------------------
  // Account Info Strip (proportional column flex by content type)
  // --------------------------------------------------------------------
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
    final fields = <(String, String, int)>[
      if (input.investorName?.trim().isNotEmpty == true)
        ('Account Name', input.investorName!.trim(), 24),
      (manyClients ? 'Clients' : 'Client Code', clientCode, 14),
      if (!manyClients && input.boId?.trim().isNotEmpty == true)
        ('BO ID', _maskBo(input.boId!.trim()), 18),
      ('Executed Stocks', '${orders.length}', 11),
    ];

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: pw.BoxDecoration(
        color: _surface,
        border: pw.Border.all(color: _line, width: 0.7),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < fields.length; i++) ...[
            if (i > 0)
              pw.Container(
                width: 0.7,
                height: 24,
                margin: const pw.EdgeInsets.symmetric(horizontal: 10),
                color: _line,
              ),
            pw.Expanded(
              flex: fields[i].$3,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    fields[i].$1.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 6.8,
                      fontWeight: pw.FontWeight.bold,
                      color: _muted,
                      letterSpacing: 0.3,
                    ),
                  ),
                  pw.SizedBox(height: 2.5),
                  pw.Text(
                    fields[i].$2,
                    maxLines: 1,
                    style: pw.TextStyle(
                      fontSize: 9.8,
                      fontWeight: pw.FontWeight.bold,
                      color: _ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // --------------------------------------------------------------------
  // Executive KPI Strip (Label + Value combinations at a glance)
  // --------------------------------------------------------------------
  static pw.Widget _kpiStrip(
    OrderSummaryData data,
    List<ClientOrder> orders,
    PdfColor brand,
  ) {
    Summary? side(String name) =>
        data.summary?.where((s) => s.side?.toUpperCase() == name).firstOrNull;
    final buy = side('BUY');
    final sell = side('SELL');
    final total = side('TOTAL');

    var netFromOrders = 0.0;
    for (final o in orders) {
      netFromOrders += o.netExecVal ?? 0;
    }
    final net = orders.isNotEmpty
        ? netFromOrders
        : ((sell?.execVal ?? 0) - (buy?.execVal ?? 0));
    final netColor = net > 0 ? _up : (net < 0 ? _down : _ink);
    final netTag = net > 0
        ? 'Flow: Cash In'
        : (net < 0 ? 'Flow: Cash Out' : 'Flow: Flat');

    return pw.Row(
      children: [
        pw.Expanded(
          child: _kpiCard(
            title: 'BUY EXECUTED',
            value: 'BDT ${_money.format(buy?.execVal ?? 0)}',
            accent: _up,
            softBg: _upSoft,
            detailLeft: 'Orders: ${buy?.orders ?? 0}',
            detailRight: 'Qty: ${_qty.format(buy?.quantity ?? 0)}',
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _kpiCard(
            title: 'SELL EXECUTED',
            value: 'BDT ${_money.format(sell?.execVal ?? 0)}',
            accent: _down,
            softBg: _downSoft,
            detailLeft: 'Orders: ${sell?.orders ?? 0}',
            detailRight: 'Qty: ${_qty.format(sell?.quantity ?? 0)}',
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _kpiCard(
            title: 'TOTAL TURNOVER',
            value: 'BDT ${_money.format(total?.execVal ?? 0)}',
            accent: brand,
            softBg: _surface,
            detailLeft: 'Orders: ${total?.orders ?? 0}',
            detailRight: 'Filled: ${_percent(total?.filled)}',
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _kpiCard(
            title: 'NET POSITION',
            value: _signed(net),
            accent: netColor,
            softBg: net > 0 ? _upSoft : (net < 0 ? _downSoft : _surface),
            detailLeft: 'Currency: BDT',
            detailRight: netTag,
          ),
        ),
      ],
    );
  }

  static pw.Widget _kpiCard({
    required String title,
    required String value,
    required PdfColor accent,
    required PdfColor softBg,
    required String detailLeft,
    required String detailRight,
  }) => pw.Container(
    padding: const pw.EdgeInsets.fromLTRB(9, 8, 9, 8),
    decoration: pw.BoxDecoration(
      color: PdfColors.white,
      border: pw.Border.all(color: _line, width: 0.7),
      borderRadius: pw.BorderRadius.circular(6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          children: [
            pw.Container(
              width: 5,
              height: 5,
              decoration: pw.BoxDecoration(
                color: accent,
                shape: pw.BoxShape.circle,
              ),
            ),
            pw.SizedBox(width: 4),
            pw.Text(
              title,
              style: pw.TextStyle(
                fontSize: 6.7,
                fontWeight: pw.FontWeight.bold,
                color: _muted,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          value,
          maxLines: 1,
          style: pw.TextStyle(
            fontSize: 9.5,
            fontWeight: pw.FontWeight.bold,
            color: accent,
          ),
        ),
        pw.SizedBox(height: 5),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: pw.BoxDecoration(
            color: softBg,
            borderRadius: pw.BorderRadius.circular(3),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                detailLeft,
                style: const pw.TextStyle(fontSize: 6.8, color: _subInk),
              ),
              pw.Text(
                detailRight,
                style: pw.TextStyle(
                  fontSize: 6.8,
                  fontWeight: pw.FontWeight.bold,
                  color: _subInk,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  // --------------------------------------------------------------------
  // Summary Table (Side | Orders | Quantity | Executed Value | Filled)
  // --------------------------------------------------------------------
  static pw.Widget _summaryTable(OrderSummaryData data, PdfColor brand) {
    Summary? side(String name) =>
        data.summary?.where((s) => s.side?.toUpperCase() == name).firstOrNull;
    final rows = [
      ('BUY', side('BUY'), _up, _upSoft),
      ('SELL', side('SELL'), _down, _downSoft),
      ('TOTAL', side('TOTAL'), _ink, _totalBg),
    ];

    return pw.Table(
      border: pw.TableBorder.all(color: _line, width: 0.6),
      columnWidths: const {
        0: pw.FixedColumnWidth(78), // Side badge
        1: pw.FlexColumnWidth(0.9), // Orders count
        2: pw.FlexColumnWidth(1.25), // Share quantity
        3: pw.FlexColumnWidth(2.15), // Executed value (BDT)
        4: pw.FlexColumnWidth(1.0), // Filled %
      },
      children: [
        _tableHeaderRow(const [
          ('Side', pw.TextAlign.left),
          ('Orders', pw.TextAlign.right),
          ('Quantity', pw.TextAlign.right),
          ('Executed Value (BDT)', pw.TextAlign.right),
          ('Fill Rate', pw.TextAlign.right),
        ], brand),
        for (final (label, s, color, badgeBg) in rows)
          pw.TableRow(
            decoration: label == 'TOTAL'
                ? const pw.BoxDecoration(color: _totalBg)
                : null,
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 7,
                  vertical: 5.5,
                ),
                child: label == 'TOTAL'
                    ? pw.Text(
                        'Total',
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          color: _ink,
                        ),
                      )
                    : pw.Align(
                        alignment: pw.Alignment.centerLeft,
                        child: pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: pw.BoxDecoration(
                            color: badgeBg,
                            borderRadius: pw.BorderRadius.circular(3),
                          ),
                          child: pw.Text(
                            label,
                            style: pw.TextStyle(
                              fontSize: 7.5,
                              fontWeight: pw.FontWeight.bold,
                              color: color,
                            ),
                          ),
                        ),
                      ),
              ),
              _cell(
                '${s?.orders ?? 0}',
                align: pw.TextAlign.right,
                bold: label == 'TOTAL',
              ),
              _cell(
                _qty.format(s?.quantity ?? 0),
                align: pw.TextAlign.right,
                bold: label == 'TOTAL',
              ),
              _cell(
                _money.format(s?.execVal ?? 0),
                align: pw.TextAlign.right,
                bold: true,
                color: label == 'TOTAL' ? _ink : color,
              ),
              _cell(
                _percent(s?.filled),
                align: pw.TextAlign.right,
                bold: label == 'TOTAL',
                color: _subInk,
              ),
            ],
          ),
      ],
    );
  }

  // --------------------------------------------------------------------
  // Executions Table (Data-type sized columns + Label/Value combinations)
  // --------------------------------------------------------------------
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

    // Column widths sized strictly by data nature:
    //  - `#`: compact fixed index column (24 pt)
    //  - `Instrument`: generous width for 10-14 char symbols (+ Client ID when multi-client)
    //  - `Buy` & `Sell`: wide paired Value + (Qty | Avg) columns so crore values never wrap
    //  - `Net (BDT)`: wide right-aligned signed value + Cash In/Out label
    final columnWidths = <int, pw.TableColumnWidth>{
      0: const pw.FixedColumnWidth(24),
      1: pw.FlexColumnWidth(manyClients ? 2.15 : 1.85),
      2: const pw.FlexColumnWidth(2.45),
      3: const pw.FlexColumnWidth(2.45),
      4: const pw.FlexColumnWidth(2.05),
    };

    return pw.Table(
      border: pw.TableBorder(
        top: const pw.BorderSide(color: _line, width: 0.7),
        bottom: const pw.BorderSide(color: _line, width: 0.8),
        left: const pw.BorderSide(color: _line, width: 0.7),
        right: const pw.BorderSide(color: _line, width: 0.7),
        horizontalInside: const pw.BorderSide(color: _softLine, width: 0.6),
        verticalInside: const pw.BorderSide(color: _softLine, width: 0.5),
      ),
      columnWidths: columnWidths,
      children: [
        _tableHeaderRow(
          [
            ('#', pw.TextAlign.center),
            (
              manyClients ? 'Instrument / Client' : 'Instrument',
              pw.TextAlign.left,
            ),
            ('Buy  (Value | Qty & Avg)', pw.TextAlign.right),
            ('Sell  (Value | Qty & Avg)', pw.TextAlign.right),
            ('Net Value (BDT)', pw.TextAlign.right),
          ],
          brand,
          repeat: true,
        ),
        for (var i = 0; i < orders.length; i++)
          _executionRow(i, orders[i], manyClients),
        _executionsTotalRow(
          orderCount: orders.length,
          buyQty: buyQty,
          buyVal: buyVal,
          sellQty: sellQty,
          sellVal: sellVal,
          net: net,
        ),
      ],
    );
  }

  static pw.TableRow _executionRow(int i, ClientOrder o, bool manyClients) {
    final net = o.netExecVal ?? 0;
    final buyQty = o.buyExecQty ?? 0;
    final sellQty = o.sellExecQty ?? 0;
    final netColor = net > 0 ? _up : (net < 0 ? _down : _ink);
    final flowLabel = net > 0 ? 'Cash In' : (net < 0 ? 'Cash Out' : 'Flat');

    return pw.TableRow(
      decoration: i.isOdd ? const pw.BoxDecoration(color: _zebra) : null,
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: [
        _cell('${i + 1}', align: pw.TextAlign.center, color: _muted),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5.5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                o.symbol ?? '--',
                maxLines: 1,
                style: pw.TextStyle(
                  fontSize: 8.8,
                  fontWeight: pw.FontWeight.bold,
                  color: _ink,
                ),
              ),
              if (manyClients) ...[
                pw.SizedBox(height: 2),
                _inlineLabelValue('Client:', o.clientCode ?? '--'),
              ] else ...[
                pw.SizedBox(height: 2),
                _sideSummaryTag(buyQty: buyQty, sellQty: sellQty),
              ],
            ],
          ),
        ),
        _sideExecutionCell(
          qty: buyQty,
          avg: o.buyAvgPx ?? 0,
          value: o.buyExecVal ?? 0,
          accent: _up,
        ),
        _sideExecutionCell(
          qty: sellQty,
          avg: o.sellAvgPx ?? 0,
          value: o.sellExecVal ?? 0,
          accent: _down,
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5.5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                _signed(net),
                maxLines: 1,
                style: pw.TextStyle(
                  fontSize: 8.6,
                  fontWeight: pw.FontWeight.bold,
                  color: netColor,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                flowLabel,
                style: pw.TextStyle(
                  fontSize: 7,
                  fontWeight: pw.FontWeight.bold,
                  color: net == 0 ? _muted : netColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Paired Value (top, bold) + `Qty: X  |  Avg: Y` (bottom) for Buy/Sell cells.
  static pw.Widget _sideExecutionCell({
    required int qty,
    required double avg,
    required double value,
    required PdfColor accent,
  }) {
    if (qty <= 0) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5.5),
        child: pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            '-',
            style: const pw.TextStyle(fontSize: 8.5, color: _muted),
          ),
        ),
      );
    }
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5.5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            _money.format(value),
            maxLines: 1,
            style: pw.TextStyle(
              fontSize: 8.6,
              fontWeight: pw.FontWeight.bold,
              color: accent,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              _inlineLabelValue('Qty:', _qty.format(qty)),
              pw.Text(
                '  |  ',
                style: const pw.TextStyle(fontSize: 6.8, color: _line),
              ),
              _inlineLabelValue('Avg:', _money.format(avg)),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _sideSummaryTag({
    required int buyQty,
    required int sellQty,
  }) {
    final String text;
    final PdfColor color;
    if (buyQty > 0 && sellQty > 0) {
      text = 'Type: Buy & Sell';
      color = _subInk;
    } else if (buyQty > 0) {
      text = 'Type: Buy';
      color = _up;
    } else if (sellQty > 0) {
      text = 'Type: Sell';
      color = _down;
    } else {
      text = 'Type: --';
      color = _muted;
    }
    return pw.Text(text, style: pw.TextStyle(fontSize: 7, color: color));
  }

  static pw.Widget _inlineLabelValue(String label, String value) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Text('$label ', style: const pw.TextStyle(fontSize: 7, color: _muted)),
      pw.Text(
        value,
        style: pw.TextStyle(
          fontSize: 7.2,
          fontWeight: pw.FontWeight.bold,
          color: _subInk,
        ),
      ),
    ],
  );

  static pw.TableRow _executionsTotalRow({
    required int orderCount,
    required int buyQty,
    required double buyVal,
    required int sellQty,
    required double sellVal,
    required double net,
  }) {
    final netColor = net > 0 ? _up : (net < 0 ? _down : _ink);
    final flowLabel = net > 0 ? 'Cash In' : (net < 0 ? 'Cash Out' : 'Flat');
    return pw.TableRow(
      decoration: const pw.BoxDecoration(
        color: _totalBg,
        border: pw.Border(top: pw.BorderSide(color: _line, width: 1.0)),
      ),
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      children: [
        _cell('', align: pw.TextAlign.center),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6.5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Total',
                style: pw.TextStyle(
                  fontSize: 8.8,
                  fontWeight: pw.FontWeight.bold,
                  color: _ink,
                ),
              ),
              pw.SizedBox(height: 1.5),
              _inlineLabelValue('Items:', '$orderCount'),
            ],
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6.5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                _money.format(buyVal),
                style: pw.TextStyle(
                  fontSize: 8.8,
                  fontWeight: pw.FontWeight.bold,
                  color: _up,
                ),
              ),
              pw.SizedBox(height: 1.5),
              _inlineLabelValue('Total Qty:', _qty.format(buyQty)),
            ],
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6.5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                _money.format(sellVal),
                style: pw.TextStyle(
                  fontSize: 8.8,
                  fontWeight: pw.FontWeight.bold,
                  color: _down,
                ),
              ),
              pw.SizedBox(height: 1.5),
              _inlineLabelValue('Total Qty:', _qty.format(sellQty)),
            ],
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6.5),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                _signed(net),
                style: pw.TextStyle(
                  fontSize: 8.8,
                  fontWeight: pw.FontWeight.bold,
                  color: netColor,
                ),
              ),
              pw.SizedBox(height: 1.5),
              pw.Text(
                flowLabel,
                style: pw.TextStyle(
                  fontSize: 7,
                  fontWeight: pw.FontWeight.bold,
                  color: net == 0 ? _muted : netColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------------
  // Footer & Helpers
  // --------------------------------------------------------------------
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

  static pw.Widget _sectionTitle(
    String text,
    PdfColor brand, {
    String? badge,
  }) => pw.Row(
    children: [
      pw.Container(
        width: 3.5,
        height: 13,
        decoration: pw.BoxDecoration(
          color: brand,
          borderRadius: pw.BorderRadius.circular(1.5),
        ),
      ),
      pw.SizedBox(width: 6),
      pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 11,
          fontWeight: pw.FontWeight.bold,
          color: _ink,
        ),
      ),
      if (badge != null) ...[
        pw.Spacer(),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: pw.BoxDecoration(
            color: _surface,
            border: pw.Border.all(color: _line, width: 0.5),
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Text(
            badge,
            style: pw.TextStyle(
              fontSize: 7,
              fontWeight: pw.FontWeight.bold,
              color: _muted,
            ),
          ),
        ),
      ],
    ],
  );

  static pw.TableRow _tableHeaderRow(
    List<(String, pw.TextAlign)> columns,
    PdfColor brand, {
    bool repeat = false,
  }) => pw.TableRow(
    repeat: repeat,
    decoration: pw.BoxDecoration(color: brand),
    children: [
      for (final (title, align) in columns)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          child: pw.Text(
            title,
            textAlign: align,
            style: pw.TextStyle(
              fontSize: 7.8,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
    ],
  );

  static pw.Widget _cell(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    bool bold = false,
    PdfColor color = _ink,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5.5),
    child: pw.Text(
      text,
      textAlign: align,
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
