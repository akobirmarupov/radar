import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/l10n.dart';
import 'content_filter.dart';
import 'guardian_api.dart';

/// Xavfsiz brauzer: faqat shu yerda ochilgan saytlar qurilmada filtrdan o'tadi.
/// 18+ / xavfli kontent topilsa — sahifa bloklanadi va ota-onaga xabar yuboriladi.
class SafeBrowserScreen extends StatefulWidget {
  const SafeBrowserScreen({super.key, required this.linkId});
  final String linkId;

  @override
  State<SafeBrowserScreen> createState() => _SafeBrowserScreenState();
}

class _SafeBrowserScreenState extends State<SafeBrowserScreen> {
  late final WebViewController _web;
  final _url = TextEditingController();
  bool _blocked = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            final hit = ContentFilter.checkUrl(req.url);
            if (hit != null) {
              _block(hit, Uri.tryParse(req.url)?.host ?? req.url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageStarted: (_) => setState(() => _loading = true),
          onPageFinished: (url) async {
            setState(() {
              _loading = false;
              _url.text = url;
            });
            await _scanPage(url);
          },
        ),
      );
    _web.loadRequest(Uri.parse('https://www.google.com/'));
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _scanPage(String url) async {
    try {
      final res = await _web.runJavaScriptReturningResult(
        "document.body ? document.body.innerText.slice(0,20000) : ''",
      );
      final text = res.toString();
      final hit = ContentFilter.checkText(text);
      if (hit != null) {
        _block(hit, Uri.tryParse(url)?.host ?? url);
      }
    } catch (_) {
      // sahifa matnini o'qib bo'lmadi — e'tiborsiz qoldiramiz
    }
  }

  Future<void> _block(FilterHit hit, String site) async {
    if (_blocked) return;
    setState(() => _blocked = true);
    await _web.loadRequest(Uri.parse('about:blank'));
    try {
      await GuardianApi.reportAlert(
        linkId: widget.linkId,
        category: hit.category,
        risk: hit.risk,
        title: hit.title,
        site: site,
      );
    } catch (_) {
      // xabar yuborilmasa ham sahifa baribir bloklanadi
    }
  }

  void _go() {
    var q = _url.text.trim();
    if (q.isEmpty) return;
    setState(() => _blocked = false);
    final isUrl = q.contains('.') && !q.contains(' ');
    final target = isUrl ? (q.startsWith('http') ? q : 'https://$q') : 'https://www.google.com/search?q=${Uri.encodeComponent(q)}';
    _web.loadRequest(Uri.parse(target));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          decoration: const InputDecoration(border: InputBorder.none, hintText: 'google.com'),
          onSubmitted: (_) => _go(),
        ),
        actions: [IconButton(icon: const Icon(Icons.arrow_forward), onPressed: _go)],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(24),
          child: Container(
            width: double.infinity,
            color: Colors.teal.withValues(alpha: 0.15),
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text('🛡 ${tr('supervision_active_banner')}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
          ),
        ),
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _web),
          if (_loading) const LinearProgressIndicator(),
          if (_blocked)
            Container(
              color: Theme.of(context).colorScheme.surface,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.block, color: Colors.red, size: 96),
                  const SizedBox(height: 24),
                  Text(tr('page_blocked'), style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 12),
                  Text(tr('page_blocked_body'), textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () {
                      setState(() => _blocked = false);
                      _web.loadRequest(Uri.parse('https://www.google.com/'));
                    },
                    child: Text(tr('back_to_safety')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
