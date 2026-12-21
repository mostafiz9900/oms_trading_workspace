import 'package:flutter/widgets.dart';

import '../data/services/screen_privacy_service.dart';

/// Hides [child] from screenshots, screen recording and the recent-apps
/// preview while it is shown and [enabled] (see [ScreenPrivacyService]).
class SecureScreen extends StatefulWidget {
  const SecureScreen({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<SecureScreen> createState() => _SecureScreenState();
}

class _SecureScreenState extends State<SecureScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.enabled) ScreenPrivacyService.acquire(this);
  }

  @override
  void didUpdateWidget(SecureScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled == oldWidget.enabled) return;
    if (widget.enabled) {
      ScreenPrivacyService.acquire(this);
    } else {
      ScreenPrivacyService.release(this);
    }
  }

  @override
  void dispose() {
    ScreenPrivacyService.release(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
