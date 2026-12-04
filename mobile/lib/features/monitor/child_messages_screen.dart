import 'package:flutter/material.dart';

import '../../core/ui.dart';
import 'monitor_api.dart';

/// Ota-ona: nazoratdagi bolaning ilxabar ilovalaridan kelgan xabarlarini ko'radi.
class ChildMessagesScreen extends StatefulWidget {
  const ChildMessagesScreen({super.key, required this.childId, required this.title});

  final String childId;
  final String title;

  @override
  State<ChildMessagesScreen> createState() => _ChildMessagesScreenState();
}

class _ChildMessagesScreenState extends State<ChildMessagesScreen> {
  bool _loading = true;
  List<CapturedMsg> _msgs = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      _msgs = await MonitorApi.childMessages(widget.childId);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _loading = false);
  }

  IconData _icon(String app) {
    switch (app) {
      case 'telegram':
        return Icons.send;
      case 'whatsapp':
        return Icons.chat;
      case 'instagram':
        return Icons.camera_alt;
      default:
        return Icons.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} — xabarlar')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _msgs.isEmpty
              ? _empty()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    itemCount: _msgs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final m = _msgs[i];
                      return ListTile(
                        leading: CircleAvatar(child: Icon(_icon(m.sourceApp), size: 20)),
                        title: Text(
                          m.sender.isEmpty ? m.sourceApp : m.sender,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(m.text),
                        trailing: Text(
                          _ago(m.postedAt),
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        isThreeLine: m.text.length > 40,
                      );
                    },
                  ),
                ),
    );
  }

  Widget _empty() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        children: const [
          SizedBox(height: 90),
          Icon(Icons.forum_outlined, size: 64, color: Colors.grey),
          SizedBox(height: 16),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              'Hali xabar yo\'q.\nBolaning telefonida nazorat yoqilgan va bildirishnoma ruxsati berilgan bo\'lishi kerak.',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'hozir';
    if (d.inMinutes < 60) return '${d.inMinutes} daq';
    if (d.inHours < 24) return '${d.inHours} soat';
    return '${t.day}.${t.month}.${t.year}';
  }
}
