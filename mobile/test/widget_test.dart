import 'package:flutter_test/flutter_test.dart';
import 'package:radar/core/config.dart';
import 'package:radar/core/l10n.dart';
import 'package:radar/core/models.dart';

void main() {
  test('tarjima va parametrlar', () {
    L10n.lang = 'uz';
    expect(tr('min_ago', {'n': '5'}), '5 daqiqa oldin');
    L10n.lang = 'ru';
    expect(tr('min_ago', {'n': '5'}), '5 мин назад');
    expect(tr('no_such_key'), 'no_such_key');
    L10n.lang = 'uz';
  });

  test('WebSocket manzili', () {
    expect(AppConfig.wsUrl('https://api.radar.uz', 'abc'), 'wss://api.radar.uz/ws/location/?token=abc');
    expect(AppConfig.wsUrl('http://10.0.2.2:8000', 'x'), 'ws://10.0.2.2:8000/ws/location/?token=x');
  });

  test('Friendship JSON', () {
    final f = Friendship.fromJson({
      'id': 'f1',
      'status': 'accepted',
      'direction': 'incoming',
      'friend': {'id': 'u1', 'full_name': 'Ali Valiyev', 'phone': '+998901234567', 'color': '#E53935'},
      'i_share': true,
      'they_share': true,
      'location': {'user_id': 'u1', 'lat': 41.3, 'lng': 69.2, 'battery': 50, 'ts': '2026-11-27T10:15:30Z'},
    });
    expect(f.isAccepted, isTrue);
    expect(f.friend.initials, 'AV');
    expect(f.location!.battery, 50);
  });
}
