import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/values/space.dart';
import '../../../../data/models/biometric_account.dart';
import '../../controllers/biometric_controller.dart';

/// "Log in as" list when fingerprint login is on for several accounts on
/// this phone. Each row can also be removed from this phone.
class BiometricAccountSheet extends StatelessWidget {
  const BiometricAccountSheet({super.key});

  static Future<BiometricAccountChoice?> show() =>
      Get.bottomSheet<BiometricAccountChoice>(
        const BiometricAccountSheet(),
        isScrollControlled: true,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Material (not a coloured Container) so the rows show their ripple.
    return Material(
      color: theme.scaffoldBackgroundColor,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: GetBuilder<BiometricController>(
            tag: 'biometric_Con',
            builder: (bio) {
              final accounts = bio.accounts;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Log in as', style: theme.textTheme.titleMedium),
                  AppSpace.spaceH10,
                  for (final account in accounts)
                    ListTile(
                      key: ValueKey('bio_account_${account.boId}'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.fingerprint),
                      title: Text(account.label),
                      onTap: () =>
                          Get.back(result: BiometricAccountChoice(account)),
                      trailing: IconButton(
                        key: ValueKey('bio_remove_${account.boId}'),
                        tooltip: 'Remove from this phone',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _confirmRemove(bio, account),
                      ),
                    ),
                  if (bio.hasLegacyLogin)
                    ListTile(
                      key: const ValueKey('bio_account_legacy'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.fingerprint),
                      title: const Text('Fingerprint login on this phone'),
                      subtitle: const Text('Set up before the update'),
                      onTap: () =>
                          Get.back(result: const BiometricAccountChoice(null)),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _confirmRemove(
    BiometricController bio,
    BiometricAccount account,
  ) async {
    final remove = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('Remove fingerprint login?'),
        content: Text(
          '${account.label} will need its password to log in on this phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('bio_remove_confirm'),
            onPressed: () => Get.back(result: true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (remove != true) return;
    await bio.removeAccount(account.boId);
    if (bio.accounts.isEmpty && !bio.hasLegacyLogin) Get.back();
  }
}
