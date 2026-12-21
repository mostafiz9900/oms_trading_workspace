import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/date_time_extensions.dart';
import '../../../../core/utils/helpers/app_helper.dart';
import '../../../../data/models/response/news_model.dart';

class NewsItemWidget extends StatelessWidget {
  final NewsModel model;
  const NewsItemWidget({super.key, required this.model});

  /// Extracts the stock/issuer prefix before `:` (e.g. `"GP: Dividend"` -> `"GP"`),
  /// falling back to the trimmed title if no `:` is present.
  static String copyableName(String title) {
    final trimmed = title.trim();
    final colonIdx = trimmed.indexOf(':');
    if (colonIdx > 0) {
      final prefix = trimmed.substring(0, colonIdx).trim();
      if (prefix.isNotEmpty) return prefix;
    }
    return trimmed;
  }

  void _copyTitle(BuildContext context, String text) {
    final toCopy = copyableName(text);
    if (toCopy.isEmpty) return;
    Clipboard.setData(ClipboardData(text: toCopy));
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Copied "$toCopy"'),
          duration: const Duration(milliseconds: 1500),
        ),
      );
      return;
    }
    Helpers.snackBarForSuccess2(bodyText: 'Copied "$toCopy"');
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final title = (model.tl ?? '').trim();
    final body = (model.nt ?? '').trim();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _copyTitle(context, title),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 16,
                          color: context.buttonColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: context.buttonColor.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (model.dt != null) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  Helpers.getTimeAgoFromDateTime('${model.dt}', '${model.t}'),
                  style: textTheme.bodySmall,
                ),
                Text(
                  "${model.dt?.standardDate}",
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ],
          if (body.isNotEmpty) ...[
            const SizedBox(height: 6),
            SelectableText(
              body,
              textAlign: TextAlign.justify,
              style: textTheme.bodyMedium?.copyWith(
                color: context.textColor,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
