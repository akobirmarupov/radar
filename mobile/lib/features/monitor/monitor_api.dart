import '../../core/api.dart';

/// Bola telefonidan ushlangan bitta xabar (ilxabar ilovasi bildirishnomasi).
class CapturedMsg {
  CapturedMsg({
    required this.id,
    required this.sourceApp,
    required this.sender,
    required this.text,
    required this.postedAt,
  });

  final String id;
  final String sourceApp;
  final String sender;
  final String text;
  final DateTime postedAt;

  factory CapturedMsg.fromJson(Map<String, dynamic> j) => CapturedMsg(
        id: j['id'] as String? ?? '',
        sourceApp: j['source_app'] as String? ?? '',
        sender: j['sender'] as String? ?? '',
        text: j['text'] as String? ?? '',
        postedAt: DateTime.tryParse(j['posted_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );
}

class MonitorApi {
  /// Ota-ona: nazoratdagi bolaning ushlangan xabarlarini oladi (ACTIVE bog'lanish shart).
  static Future<List<CapturedMsg>> childMessages(
    String childId, {
    String? app,
    int limit = 200,
  }) async {
    final r = await Api.call((d) => d.get(
          '/monitor/$childId/messages/',
          queryParameters: {
            if (app != null && app.isNotEmpty) 'app': app,
            'limit': limit,
          },
        ));
    final data = Map<String, dynamic>.from(r.data as Map);
    return ((data['messages'] as List?) ?? const [])
        .map((e) => CapturedMsg.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}
