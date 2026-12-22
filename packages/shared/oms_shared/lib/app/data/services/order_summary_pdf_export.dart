import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/utils/helpers/log_helper.dart';
import '../../core/values/app_config.dart';
import '../models/response/order_summary_model.dart';
import '../models/response/user_profile.dart';
import 'order_summary_pdf.dart';

/// A built order-summary PDF and its file name.
class OrderSummaryPdfFile {
  const OrderSummaryPdfFile(this.bytes, this.fileName);

  final Uint8List bytes;
  final String fileName;
}

/// Builds the order-summary PDF for this house (its app icon, name and
/// brand colour), then saves it where the user picks or shares it. Neither
/// needs a storage permission: saving goes through the system file picker
/// (Android: Downloads by default; iOS: Files), sharing through a temp file.
abstract final class OrderSummaryPdfExport {
  static Future<OrderSummaryPdfFile> build({
    required OrderSummaryData data,
    UserDetail? user,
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
    return OrderSummaryPdfFile(
      bytes,
      OrderSummaryPdf.fileName(AppConfig.houseName, now),
    );
  }

  /// Opens the system "save" picker. Returns where it was saved, or null
  /// when the user cancelled.
  static Future<String?> save(OrderSummaryPdfFile file) =>
      FlutterFileDialog.saveFile(
        params: SaveFileDialogParams(
          data: file.bytes,
          fileName: file.fileName,
          mimeTypesFilter: const ['application/pdf'],
        ),
      );

  /// Opens the share sheet. [origin] is where it points from on iPad.
  static Future<void> share(OrderSummaryPdfFile file, {Rect? origin}) async {
    final dir = await getTemporaryDirectory();
    final temp = File('${dir.path}/${file.fileName}');
    await temp.writeAsBytes(file.bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(temp.path, mimeType: 'application/pdf')],
        subject: '${AppConfig.houseName} order summary',
        sharePositionOrigin: origin,
      ),
    );
  }

  /// Removes temporary order-summary PDFs created for sharing (called on
  /// logout so investor BO ID / client code / trade history does not linger).
  static Future<void> cleanupTempExports() async {
    try {
      final dir = await getTemporaryDirectory();
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : '';
        if (name.endsWith('.pdf') && name.contains('order-summary')) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {
      // Missing plugin in unit tests or inaccessible temp dir — safe to ignore.
    }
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
