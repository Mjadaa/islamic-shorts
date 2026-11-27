import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/theme.dart';
import '../reels/reels_tab.dart';
import 'parse_link.dart';

/// Manually added TikTok / Instagram / YouTube links, shown once each in the reels feed.
class LinksPage extends StatefulWidget {
  const LinksPage({super.key, required this.prefs});
  final SharedPreferences prefs;
  @override
  State<LinksPage> createState() => _LinksPageState();
}

class _LinksPageState extends State<LinksPage> {
  final _input = TextEditingController();
  late List<ParsedLink> _links = loadManualLinks(widget.prefs);
  String? _error;

  Future<void> _save() =>
      widget.prefs.setStringList(manualLinksKey, [for (final l in _links) jsonEncode(l.toJson())]);

  Future<void> _add() async {
    final parsed = parseLink(_input.text);
    if (!parsed.ok) {
      setState(() => _error = parsed.error);
      return;
    }
    setState(() {
      _error = null;
      _links = [parsed, ..._links.where((l) => l.url != parsed.url)];
      _input.clear();
    });
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('روابط تيك توك وإنستغرام'), backgroundColor: AppColors.ink),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('الصق رابط مقطع ليظهر بين المقاطع مرة واحدة.', style: TextStyle(color: AppColors.mist)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(hintText: 'https://www.tiktok.com/@…/video/…', border: OutlineInputBorder()),
                  onSubmitted: (_) => _add(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _add, child: const Text('إضافة')),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ),
          const SizedBox(height: 12),
          for (final l in _links)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.url ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr,
                  style: const TextStyle(color: AppColors.mist, fontSize: 13)),
              subtitle: Text(platformNames[l.platform] ?? ''),
              trailing: TextButton(
                onPressed: () async {
                  setState(() => _links = [..._links]..remove(l));
                  await _save();
                },
                child: const Text('حذف', style: TextStyle(color: AppColors.danger)),
              ),
            ),
        ],
      ),
    );
  }
}
