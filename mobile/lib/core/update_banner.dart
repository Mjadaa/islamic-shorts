import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';
import 'update_check.dart';

enum UpdateStage { downloading, installing, failed }

class UpdateProgress {
  const UpdateProgress.downloading(this.percent) : stage = UpdateStage.downloading;
  const UpdateProgress.installing() : stage = UpdateStage.installing, percent = 100;
  const UpdateProgress.failed() : stage = UpdateStage.failed, percent = 0;
  final UpdateStage stage;
  final int percent;
}

/// Downloads the APK inside the app and opens Android's installer (the user taps «تثبيت»).
Stream<UpdateProgress> otaInstall(String url) => OtaUpdate()
    .execute(url, destinationFilename: 'islamic-shorts-update.apk')
    .map((e) => switch (e.status) {
          OtaStatus.DOWNLOADING => UpdateProgress.downloading(int.tryParse(e.value ?? '') ?? 0),
          OtaStatus.INSTALLING || OtaStatus.INSTALLATION_DONE => const UpdateProgress.installing(),
          _ => const UpdateProgress.failed(),
        })
    .transform(StreamTransformer.fromHandlers(handleError: (e, st, sink) => sink.add(const UpdateProgress.failed())));

/// A strip at the top of the app when a newer APK is on GitHub Releases.
/// «تحديث» downloads it in the app and opens the installer: two taps in total.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({super.key, required this.check, this.install = otaInstall});
  final Future<UpdateInfo?> Function() check;
  final Stream<UpdateProgress> Function(String apkUrl) install;
  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  UpdateInfo? _info;
  UpdateProgress? _progress;
  StreamSubscription<UpdateProgress>? _sub;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    widget.check().then((i) {
      if (mounted) setState(() => _info = i);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _openPage() => launchUrl(Uri.parse(_info!.pageUrl), mode: LaunchMode.externalApplication);

  void _update() {
    final url = _info!.apkUrl;
    if (url == null) return _openPage();
    setState(() => _progress = const UpdateProgress.downloading(0));
    _sub?.cancel();
    _sub = widget.install(url).listen((p) {
      if (mounted) setState(() => _progress = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    if (info == null || _dismissed) return const SizedBox.shrink();
    final p = _progress;
    final (String text, List<Widget> actions) = switch (p?.stage) {
      null => (
          'يتوفر تحديث (${info.version})',
          [TextButton(onPressed: _update, child: const Text('تحديث'))],
        ),
      UpdateStage.downloading => ('جارٍ تنزيل التحديث… ${p!.percent}%', const <Widget>[]),
      UpdateStage.installing => ('اضغط «تثبيت» في الشاشة التالية', const <Widget>[]),
      UpdateStage.failed => (
          'تعذّر التنزيل داخل التطبيق',
          [TextButton(onPressed: _openPage, child: const Text('فتح صفحة التنزيل'))],
        ),
    };
    return Material(
      color: AppColors.ink2,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(child: Text(text)),
                  ...actions,
                  if (p?.stage != UpdateStage.downloading)
                    IconButton(icon: const Icon(Icons.close, size: 18), tooltip: 'إغلاق', onPressed: () => setState(() => _dismissed = true)),
                ],
              ),
            ),
            if (p?.stage == UpdateStage.downloading)
              LinearProgressIndicator(value: p!.percent / 100, minHeight: 2, color: AppColors.brass),
          ],
        ),
      ),
    );
  }
}
