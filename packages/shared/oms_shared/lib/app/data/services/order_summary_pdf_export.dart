import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/utils/helpers/log_helper.dart';
import '../../core/values/app_config.dart';
import '../models/response/order_summary_model.dart';
import '../models/response/user_profile.dart';
import 'order_summary_pdf.dart';

/// Builds the order-summary PDF for this house (its app icon, name and
/// brand colour) and opens the share sheet, where the user can save it to
/// Files / Downloads or send it. The file goes to the app's temp folder, so
/// no storage permission is needed.
abstract final class OrderSummaryPdfExport {
  /// [origin] is where the share sheet points from on iPad.
  static Future<void> share({
    required OrderSummaryData data,
    UserDetail? user,
    Rect? origin,
  }) async {
    final now = DateTime.now();
    final bytes = await OrderSummaryPdf.build(
      OrderSummaryPdfInput(
        houseName: AppConfig.houseName,
        brandColorHex: AppConfig.house.primaryColor,
        generatedAt: now,
        data: data,
        appIconPng: await _appIcon(),
        investorName: user?.investorName,
        clientCode: user?.investorCode,
        boId: user?.boId,
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/${OrderSummaryPdf.fileName(AppConfig.houseName, now)}',
    );
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: '${AppConfig.houseName} order summary',
        sharePositionOrigin: origin,
      ),
    );
  }

  /// The house icon (`OMS_BRAND_APP_ICON_ASSET`); null → initials instead.
  static Future<Uint8List?> _appIcon() async {
    try {
      final data = await rootBundle.load(AppConfig.house.appIconAsset);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } catch (e) {
      printLog('order summary pdf: no app icon ($e)');
      return null;
    }
  }
}
