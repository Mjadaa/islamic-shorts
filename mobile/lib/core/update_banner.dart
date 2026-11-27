import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';
import 'update_check.dart';

/// A strip at the top of the app when a newer APK is on GitHub Releases.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({super.key, required this.check});
  final Future<UpdateInfo?> Function() check;
  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  UpdateInfo? _info;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    widget.check().then((i) {
      if (mounted) setState(() => _info = i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null || _dismissed) return const SizedBox.shrink();
    return Material(
      color: AppColors.ink2,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          child: Row(
            children: [
              Expanded(child: Text('يتوفر تحديث (${info.version})')),
              TextButton(
                onPressed: () => launchUrl(Uri.parse(info.pageUrl), mode: LaunchMode.externalApplication),
                child: const Text('تنزيل'),
              ),
              IconButton(icon: const Icon(Icons.close, size: 18), tooltip: 'إغلاق', onPressed: () => setState(() => _dismissed = true)),
            ],
          ),
        ),
      ),
    );
  }
}
