import '../../core/api.dart';

/// Ota-ona ↔ bola bog'lanishi (shaffof oila nazorati).
class GuardianLink {
  GuardianLink({
    required this.id,
    required this.role,
    required this.status,
    required this.guardianName,
    required this.childName,
    required this.childId,
    required this.childLabel,
    required this.unhandledAlerts,
    required this.alertCategories,
  });

  final String id;
  final String role; // 'guardian' yoki 'child'
  final String status;
  final String guardianName;
  final String childName;
  final String childId;
  final String childLabel;
  final int unhandledAlerts;
  final List<String> alertCategories;

  static String _name(Map? u) => (u?['full_name'] as String?)?.trim().isNotEmpty == true
      ? u!['full_name'] as String
      : (u?['phone'] as String? ?? '');

  factory GuardianLink.fromJson(Map<String, dynamic> j) => GuardianLink(
        id: j['id'] as String,
        role: j['role'] as String? ?? 'child',
        status: j['status'] as String? ?? 'active',
        guardianName: _name(j['guardian'] as Map?),
        childName: _name(j['child'] as Map?),
        childId: ((j['child'] as Map?)?['id'] as String?) ?? '',
        childLabel: (j['child_label'] as String?) ?? '',
        unhandledAlerts: (j['unhandled_alerts'] as int?) ?? 0,
        alertCategories:
            ((j['alert_categories'] as List?) ?? const []).map((e) => e.toString()).toList(),
      );

  String get childDisplay => childLabel.isNotEmpty ? childLabel : childName;
}

class SafetyAlert {
  SafetyAlert({
    required this.id,
    required this.category,
    required this.categoryLabel,
    required this.risk,
    required this.title,
    required this.site,
    required this.childLabel,
    required this.occurredAt,
    required this.handled,
  });

  final String id;
  final String category;
  final String categoryLabel;
  final String risk;
  final String title;
  final String site;
  final String childLabel;
  final DateTime occurredAt;
  final bool handled;

  factory SafetyAlert.fromJson(Map<String, dynamic> j) => SafetyAlert(
        id: j['id'] as String,
        category: j['category'] as String? ?? 'other',
        categoryLabel: j['category_label'] as String? ?? '',
        risk: j['risk'] as String? ?? 'medium',
        title: j['title'] as String? ?? '',
        site: j['site'] as String? ?? '',
        childLabel: j['child_label'] as String? ?? '',
        occurredAt: DateTime.tryParse(j['occurred_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        handled: j['handled_at'] != null,
      );
}

class Supervisor {
  Supervisor(this.linkId, this.name, this.since);
  final String linkId;
  final String name;
  final DateTime? since;
}

class GuardianApi {
  /// Ota-ona: bolani ulash uchun kod yaratadi.
  static Future<Map<String, dynamic>> createPairingCode(String childLabel) async {
    final r = await Api.call((d) => d.post('/guardian/pairing-code/', data: {'child_label': childLabel}));
    return Map<String, dynamic>.from(r.data as Map);
  }

  /// Rozilikdan oldin: kod egasini (ota-onani) ko'rish (informed consent).
  static Future<Map<String, String>> previewCode(String code) async {
    final r = await Api.call((d) => d.get('/guardian/pairing-code/${code.trim().toUpperCase()}/preview/'));
    final m = Map<String, dynamic>.from(r.data as Map);
    return {
      'guardian_name': (m['guardian_name'] ?? '').toString(),
      'child_label': (m['child_label'] ?? '').toString(),
    };
  }

  /// Bola: kodni kiritib, ochiq rozilik bilan ulanadi.
  static Future<GuardianLink> pair(String code, bool consent) async {
    final r = await Api.call(
      (d) => d.post('/guardian/pair/', data: {'code': code.trim().toUpperCase(), 'consent': consent}),
    );
    return GuardianLink.fromJson(Map<String, dynamic>.from(r.data as Map));
  }

  static Future<List<GuardianLink>> links({String? role}) async {
    final r = await Api.call((d) => d.get('/guardian/links/', queryParameters: {if (role != null) 'role': role}));
    return (r.data as List).map((e) => GuardianLink.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  static Future<void> revoke(String linkId) =>
      Api.call((d) => d.delete('/guardian/links/$linkId/'));

  static Future<void> setCategories(String linkId, List<String> categories) =>
      Api.call((d) => d.patch('/guardian/links/$linkId/', data: {'alert_categories': categories}));

  /// Bola: meni hozir kim nazorat qilyapti (shaffoflik).
  static Future<List<Supervisor>> supervision() async {
    final r = await Api.call((d) => d.get('/guardian/supervision/'));
    final data = Map<String, dynamic>.from(r.data as Map);
    return ((data['guardians'] as List?) ?? const [])
        .map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          final g = Map<String, dynamic>.from(m['guardian'] as Map);
          return Supervisor(
            m['link_id'] as String,
            g['name'] as String? ?? '',
            DateTime.tryParse(m['since'] as String? ?? ''),
          );
        })
        .toList();
  }

  static Future<List<SafetyAlert>> alerts({bool unhandledOnly = false}) async {
    final r = await Api.call(
      (d) => d.get('/guardian/alerts/', queryParameters: {if (unhandledOnly) 'unhandled': '1'}),
    );
    return (r.data as List).map((e) => SafetyAlert.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  /// Bola telefoni: xavfsiz brauzerda aniqlangan hodisani yuboradi.
  static Future<void> reportAlert({
    required String linkId,
    required String category,
    required String risk,
    required String title,
    String source = 'web',
    String site = '',
  }) =>
      Api.call((d) => d.post('/guardian/alerts/', data: {
            'link': linkId,
            'category': category,
            'risk': risk,
            'title': title,
            'source': source,
            'site': site,
          }));

  static Future<void> markHandled(String alertId) =>
      Api.call((d) => d.post('/guardian/alerts/$alertId/handled/'));
}
