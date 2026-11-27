import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../app/theme.dart';
import '../store/local_store.dart';
import 'readers.dart';

/// Fatwa websites read inside the app from their own pages (no copying of their content).
class FatwaSite {
  const FatwaSite(this.id, this.name, this.home, this.hosts, this._search);
  final String id;
  final String name;
  final String home;
  final Set<String> hosts;
  final Uri Function(String q) _search;
  Uri searchUri(String q) => _search(q);
}

final fatwaSites = [
  FatwaSite('islamqa', 'الإسلام سؤال وجواب', 'https://islamqa.info/ar', {'islamqa.info'},
      (q) => Uri.https('islamqa.info', '/ar/search', {'q': q})),
  FatwaSite('islamweb', 'إسلام ويب', 'https://www.islamweb.net/ar/fatwa/', {'islamweb.net'},
      (q) => Uri.https('www.islamweb.net', '/ar/fatwa/', {'page': 'websearch', 'stxt': q})),
];

FatwaSite? siteOf(Uri u) {
  final host = u.host.toLowerCase();
  for (final s in fatwaSites) {
    if (s.hosts.any((h) => host == h || host.endsWith('.$h'))) return s;
  }
  return null;
}

/// Only these two sites open inside the app; any other link opens in the phone's browser.
bool isFatwaSite(Uri u) => u.scheme == 'https' && siteOf(u) != null;

String webSaveKey(String url) => 'web:$url';
Map<String, dynamic> webSaveData(String url, String title) =>
    {'url': url, 'title': title, 'site': siteOf(Uri.parse(url))?.name ?? ''};

/// Library section: the two sites and a search box.
class FatwaSitesPage extends StatefulWidget {
  const FatwaSitesPage({super.key, required this.store});
  final ReelsStore store;
  @override
  State<FatwaSitesPage> createState() => _FatwaSitesPageState();
}

class _FatwaSitesPageState extends State<FatwaSitesPage> {
  final _q = TextEditingController();
  FatwaSite _site = fatwaSites.first;

  void _open(Uri u) => Navigator.push(context, MaterialPageRoute(builder: (_) => WebPage(url: u.toString(), store: widget.store)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('فتاوى المواقع'), backgroundColor: AppColors.ink),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('تُعرض الفتاوى من مواقعها الرسمية داخل التطبيق.', style: TextStyle(color: AppColors.mist)),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [for (final s in fatwaSites) ButtonSegment(value: s.id, label: Text(s.name))],
            selected: {_site.id},
            onSelectionChanged: (v) => setState(() => _site = fatwaSites.firstWhere((s) => s.id == v.first)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(hintText: 'ابحث عن فتوى…', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
            onSubmitted: (q) {
              if (q.trim().isNotEmpty) _open(_site.searchUri(q.trim()));
            },
          ),
          const SizedBox(height: 16),
          for (final s in fatwaSites)
            ListTile(
              leading: const Icon(Icons.public, color: AppColors.brass),
              title: Text(s.name, style: const TextStyle(fontFamily: AppText.naskh, fontSize: 18)),
              subtitle: Text(Uri.parse(s.home).host, textDirection: TextDirection.ltr, style: const TextStyle(color: AppColors.mist)),
              onTap: () => _open(Uri.parse(s.home)),
            ),
        ]),
      );
}

/// In-app browser for the fatwa sites: back navigates inside the site, save keeps the link.
class WebPage extends StatefulWidget {
  const WebPage({super.key, required this.url, this.store});
  final String url;
  final ReelsStore? store;
  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  int _progress = 0;
  late final WebViewController _web = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(NavigationDelegate(
      onProgress: (p) => mounted ? setState(() => _progress = p) : null,
      onNavigationRequest: (r) {
        final u = Uri.tryParse(r.url);
        if (u != null && isFatwaSite(u)) return NavigationDecision.navigate;
        // other sites open in the phone's browser; app links (intent:, market:, tel:…) are dropped
        if (u != null && r.isMainFrame && (u.scheme == 'https' || u.scheme == 'http')) {
          launchUrl(u, mode: LaunchMode.externalApplication);
        }
        return NavigationDecision.prevent;
      },
    ))
    ..loadRequest(Uri.parse(widget.url));

  Future<void> _save() async {
    final url = await _web.currentUrl() ?? widget.url;
    final title = await _web.getTitle() ?? url;
    if (!mounted || widget.store == null) return;
    await saveItem(context, widget.store!, webSaveKey(url), 'web', webSaveData(url, title));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          if (await _web.canGoBack()) {
            await _web.goBack();
          } else if (context.mounted) {
            Navigator.pop(context);
          }
        },
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.ink,
            title: Text(siteOf(Uri.parse(widget.url))?.name ?? ''),
            actions: [
              if (widget.store != null) IconButton(icon: const Icon(Icons.bookmark_add_outlined), tooltip: 'حفظ الفتوى', onPressed: _save),
              IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: 'مشاركة',
                onPressed: () async => SharePlus.instance.share(ShareParams(text: await _web.currentUrl() ?? widget.url)),
              ),
              IconButton(
                icon: const Icon(Icons.open_in_browser),
                tooltip: 'فتح في المتصفح',
                onPressed: () async => launchUrl(Uri.parse(await _web.currentUrl() ?? widget.url), mode: LaunchMode.externalApplication),
              ),
            ],
            bottom: _progress < 100
                ? PreferredSize(preferredSize: const Size.fromHeight(2), child: LinearProgressIndicator(value: _progress / 100, minHeight: 2))
                : null,
          ),
          body: WebViewWidget(controller: _web),
        ),
      );
}
