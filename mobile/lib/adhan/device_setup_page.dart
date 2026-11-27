import 'package:android_intent_plus/android_intent.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'adhan_service.dart';

import '../app/theme.dart';

const _pkg = 'com.islamicshorts.app';

/// Walks the user through what their phone needs so the adhan fires with the app closed.
/// Xiaomi/Redmi/POCO (MIUI/HyperOS) kill background apps unless autostart is on and
/// battery use is unrestricted.
class DeviceSetupPage extends StatefulWidget {
  const DeviceSetupPage({super.key});
  @override
  State<DeviceSetupPage> createState() => _DeviceSetupPageState();
}

class _DeviceSetupPageState extends State<DeviceSetupPage> {
  String _maker = '';

  @override
  void initState() {
    super.initState();
    DeviceInfoPlugin().androidInfo.then((i) => setState(() => _maker = i.manufacturer.toLowerCase()));
  }

  bool get _xiaomi => ['xiaomi', 'redmi', 'poco'].any(_maker.contains);

  Future<void> _open(AndroidIntent primary, [AndroidIntent? fallback]) async {
    try {
      await primary.launch();
    } catch (_) {
      await (fallback ?? _appDetails).launch();
    }
  }

  static const _appDetails = AndroidIntent(action: 'android.settings.APPLICATION_DETAILS_SETTINGS', data: 'package:$_pkg');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إعداد الجوال للأذان'), backgroundColor: AppColors.ink),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _xiaomi
                ? 'جوالك من شاومي: هذه الخطوات ضرورية، وإلا قد لا يعمل الأذان والتطبيق مغلق.'
                : 'هذه الخطوات تضمن عمل الأذان والتطبيق مغلق.',
            style: const TextStyle(fontSize: 15, height: 1.7),
          ),
          const SizedBox(height: 12),
          _Step(
            n: 1,
            title: 'السماح بالإشعارات',
            body: 'ليظهر الأذان على شاشة القفل.',
            action: 'سماح',
            onTap: () => FlutterForegroundTask.requestNotificationPermission(),
          ),
          _Step(
            n: 2,
            title: 'البطارية: بلا قيود',
            body: 'حتى لا يوقف النظام التطبيق في الخلفية.',
            action: 'فتح الإعداد',
            onTap: () async {
              final ok = await FlutterForegroundTask.requestIgnoreBatteryOptimization();
              if (!ok) await _appDetails.launch();
            },
          ),
          if (_xiaomi) ...[
            _Step(
              n: 3,
              title: 'التشغيل التلقائي (Autostart)',
              body: 'فعّل «التشغيل التلقائي» لتطبيق «مقاطع العلماء».',
              action: 'فتح الإعداد',
              onTap: () => _open(const AndroidIntent(
                componentName: 'com.miui.permcenter.autostart.AutoStartManagementActivity',
                package: 'com.miui.securitycenter',
              )),
            ),
            const _Step(
              n: 4,
              title: 'قفل التطبيق في قائمة التطبيقات الأخيرة',
              body: 'افتح قائمة التطبيقات الأخيرة، اضغط مطولًا على «مقاطع العلماء» واختر القفل 🔒.',
            ),
          ],
          FutureBuilder<SharedPreferences>(
            future: SharedPreferences.getInstance(),
            builder: (_, s) {
              final err = s.data?.getString(lastAdhanErrorKey);
              return err == null
                  ? const SizedBox()
                  : Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('آخر خطأ في تشغيل الأذان: $err', style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
                    );
            },
          ),
          const SizedBox(height: 8),
          const Text('بعد الانتهاء: ارجع واضغط «تجربة الأذان بعد دقيقة» ثم اقفل الشاشة.',
              style: TextStyle(color: AppColors.mist, height: 1.6)),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, required this.body, this.action, this.onTap});
  final int n;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        color: AppColors.ink2,
        child: ListTile(
          leading: CircleAvatar(backgroundColor: AppColors.brass, foregroundColor: AppColors.ink, child: Text('$n')),
          title: Text(title),
          subtitle: Text(body),
          trailing: action == null ? null : TextButton(onPressed: onTap, child: Text(action!)),
        ),
      );
}
