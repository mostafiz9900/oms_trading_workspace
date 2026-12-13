import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/values/assets.dart';
import '../../../../core/values/colors.dart';

/// Body of the "Update required" dialog shown when the store has a newer
/// version. Only the look: HomeView keeps it non-dismissible and opens the
/// store link in [onUpdate].
class ForceUpdateDialog extends StatelessWidget {
  const ForceUpdateDialog({
    super.key,
    required this.houseName,
    required this.latestVersion,
    required this.isIOS,
    required this.onUpdate,
    this.currentVersion,
  });

  final String houseName;
  final String? currentVersion;
  final String latestVersion;
  final bool isIOS;
  final VoidCallback onUpdate;

  static const updateButtonKey = Key('force_update_button');
  static const maxWidth = 400.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = ColorConstants.secondaryColorLight;
    final button = context.buttonColor;
    final muted = context.unselectColor;
    final store = isIOS ? 'App Store' : 'Google Play';

    return Dialog(
      backgroundColor: context.cardColor,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _AppBadge(accent: accent),
              const SizedBox(height: 18),
              Text(
                'Update required',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                  color: context.textColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'A new version of $houseName is available. '
                'Please update to continue trading.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: muted,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              _VersionRow(
                current: currentVersion,
                latest: latestVersion,
                accent: accent,
              ),
              const SizedBox(height: 16),
              _InfoLine(
                icon: Icons.verified_user_outlined,
                text:
                    'Your account, portfolio and orders are kept on the '
                    'server. Nothing is lost when you update.',
                color: muted,
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: updateButtonKey,
                  onPressed: onUpdate,
                  style: FilledButton.styleFrom(
                    backgroundColor: button,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    // From the theme, so the house font (IBM Plex Sans) is kept.
                    textStyle: theme.textTheme.labelLarge?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  icon: Icon(
                    isIOS ? Icons.apple : Icons.shop_rounded,
                    size: 20,
                  ),
                  label: Text('Update on $store', textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'This update is required to keep using the app.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The house's app icon with a small "update" badge.
class _AppBadge extends StatelessWidget {
  const _AppBadge({required this.accent});

  final Color accent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 76,
            height: 76,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: accent.withValues(alpha: 0.25)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.asset(
                AssetsConstants.appLogo,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    Icon(Icons.trending_up_rounded, size: 40, color: accent),
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
                border: Border.all(color: context.cardColor, width: 3),
              ),
              child: const Icon(
                Icons.arrow_downward_rounded,
                size: 16,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Installed 1.0.0 → Latest 1.0.1"; only the latest pill without a known
/// installed version.
class _VersionRow extends StatelessWidget {
  const _VersionRow({
    required this.current,
    required this.latest,
    required this.accent,
  });

  final String? current;
  final String latest;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final installed = current?.split('+').first.trim();
    final latestPill = _VersionPill(
      label: 'Latest',
      version: latest,
      color: accent,
      filled: true,
    );
    if (installed == null || installed.isEmpty) return latestPill;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        _VersionPill(
          label: 'Installed',
          version: installed,
          color: context.unselectColor,
          filled: false,
        ),
        Icon(
          Icons.arrow_forward_rounded,
          size: 18,
          color: context.unselectColor,
        ),
        latestPill,
      ],
    );
  }
}

class _VersionPill extends StatelessWidget {
  const _VersionPill({
    required this.label,
    required this.version,
    required this.color,
    required this.filled,
  });

  final String label;
  final String version;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: filled
            ? color.withValues(alpha: 0.12)
            : context.tapCustomBgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: filled ? color.withValues(alpha: 0.45) : context.borderColor,
        ),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label  ',
              style: theme.textTheme.labelSmall?.copyWith(
                color: context.unselectColor,
              ),
            ),
            TextSpan(
              text: 'v$version',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: filled ? color : context.textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.tapCustomBgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: ColorConstants.success),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
