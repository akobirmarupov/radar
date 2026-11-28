import 'package:flutter/material.dart';

Color parseColor(String? hex, [Color fallback = const Color(0xFF3949AB)]) {
  if (hex == null || !hex.startsWith('#')) return fallback;
  var h = hex.substring(1);
  if (h.length == 6) h = 'FF$h';
  final v = int.tryParse(h, radix: 16);
  return v == null ? fallback : Color(v);
}

DateTime? parseDate(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

class PublicUser {
  final String id;
  final String fullName;
  final String phone;
  final String? avatar;
  final Color color;
  final DateTime? lastSeenAt;
  final bool online;

  PublicUser({
    required this.id,
    required this.fullName,
    required this.phone,
    this.avatar,
    required this.color,
    this.lastSeenAt,
    this.online = false,
  });

  String get displayName => fullName.isNotEmpty ? fullName : phone;
  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.take(2).map((p) => p.characters.first.toUpperCase()).join();
  }

  factory PublicUser.fromJson(Map<String, dynamic> j) => PublicUser(
        id: j['id'].toString(),
        fullName: (j['full_name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        avatar: j['avatar']?.toString(),
        color: parseColor(j['color']?.toString()),
        lastSeenAt: parseDate(j['last_seen_at']),
        online: j['online'] == true,
      );
}

class Me {
  final String id;
  final String phone;
  final String fullName;
  final String? avatar;
  final String color;
  final Map<String, dynamic> settings;
  final bool sharingActive;

  Me({
    required this.id,
    required this.phone,
    required this.fullName,
    this.avatar,
    required this.color,
    required this.settings,
    required this.sharingActive,
  });

  bool get profileComplete => fullName.trim().isNotEmpty;
  bool get blur => settings['blur'] == true;
  String? get pausedUntil => settings['paused_until']?.toString();

  factory Me.fromJson(Map<String, dynamic> j) => Me(
        id: j['id'].toString(),
        phone: j['phone'].toString(),
        fullName: (j['full_name'] ?? '').toString(),
        avatar: j['avatar']?.toString(),
        color: (j['color'] ?? '#3949AB').toString(),
        settings: Map<String, dynamic>.from(j['settings'] ?? {}),
        sharingActive: j['sharing_active'] != false,
      );
}

class FriendLocation {
  final String userId;
  final double lat;
  final double lng;
  final double? accuracy;
  final double? speed;
  final double? heading;
  final int? battery;
  final bool charging;
  final String activity;
  final bool blurred;
  final DateTime ts;
  final bool online;
  final DateTime? lastSeen;

  FriendLocation({
    required this.userId,
    required this.lat,
    required this.lng,
    this.accuracy,
    this.speed,
    this.heading,
    this.battery,
    this.charging = false,
    this.activity = 'unknown',
    this.blurred = false,
    required this.ts,
    this.online = false,
    this.lastSeen,
  });

  factory FriendLocation.fromJson(Map<String, dynamic> j) => FriendLocation(
        userId: j['user_id'].toString(),
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        accuracy: (j['accuracy'] as num?)?.toDouble(),
        speed: (j['speed'] as num?)?.toDouble(),
        heading: (j['heading'] as num?)?.toDouble(),
        battery: (j['battery'] as num?)?.toInt(),
        charging: j['charging'] == true,
        activity: (j['activity'] ?? 'unknown').toString(),
        blurred: j['blurred'] == true,
        ts: parseDate(j['ts']) ?? DateTime.now(),
        online: j['online'] == true,
        lastSeen: parseDate(j['last_seen_at']),
      );

  FriendLocation copyWith({bool? online, DateTime? lastSeen}) => FriendLocation(
        userId: userId,
        lat: lat,
        lng: lng,
        accuracy: accuracy,
        speed: speed,
        heading: heading,
        battery: battery,
        charging: charging,
        activity: activity,
        blurred: blurred,
        ts: ts,
        online: online ?? this.online,
        lastSeen: lastSeen ?? this.lastSeen,
      );

  /// Oxirgi yangilanish 2 daqiqadan yangi bo'lsa ham «onlayn» deb hisoblaymiz.
  bool get isLive => online || DateTime.now().difference(ts).inMinutes < 2;
}

class Friendship {
  final String id;
  final String status;
  final String direction;
  final PublicUser friend;
  final bool iShare;
  final bool theyShare;
  final FriendLocation? location;

  Friendship({
    required this.id,
    required this.status,
    required this.direction,
    required this.friend,
    required this.iShare,
    required this.theyShare,
    this.location,
  });

  bool get isAccepted => status == 'accepted';
  bool get isIncoming => status == 'pending' && direction == 'incoming';
  bool get isOutgoing => status == 'pending' && direction == 'outgoing';
  bool get isBlocked => status == 'blocked';

  factory Friendship.fromJson(Map<String, dynamic> j) => Friendship(
        id: j['id'].toString(),
        status: j['status'].toString(),
        direction: j['direction'].toString(),
        friend: PublicUser.fromJson(Map<String, dynamic>.from(j['friend'])),
        iShare: j['i_share'] == true,
        theyShare: j['they_share'] == true,
        location: j['location'] == null
            ? null
            : FriendLocation.fromJson(Map<String, dynamic>.from(j['location'])),
      );
}

class Circle {
  final int id;
  final String name;
  final bool isOwner;
  final List<PublicUser> members;

  Circle({required this.id, required this.name, required this.isOwner, required this.members});

  factory Circle.fromJson(Map<String, dynamic> j) => Circle(
        id: j['id'] as int,
        name: j['name'].toString(),
        isOwner: j['is_owner'] == true,
        members: (j['members'] as List? ?? [])
            .map((m) => PublicUser.fromJson(Map<String, dynamic>.from(m['user'])))
            .toList(),
      );
}

class PlaceAlert {
  final String userId;
  final bool onEnter;
  final bool onExit;
  PlaceAlert(this.userId, this.onEnter, this.onExit);

  Map<String, dynamic> toJson() => {'user_id': userId, 'on_enter': onEnter, 'on_exit': onExit};
}

class Place {
  final int id;
  final String name;
  final String icon;
  final double lat;
  final double lng;
  final int radiusM;
  final List<PlaceAlert> alerts;

  Place({
    required this.id,
    required this.name,
    required this.icon,
    required this.lat,
    required this.lng,
    required this.radiusM,
    required this.alerts,
  });

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        id: j['id'] as int,
        name: j['name'].toString(),
        icon: (j['icon'] ?? 'place').toString(),
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        radiusM: (j['radius_m'] as num).toInt(),
        alerts: (j['alerts'] as List? ?? [])
            .map((a) => PlaceAlert(a['user_id'].toString(), a['on_enter'] == true, a['on_exit'] == true))
            .toList(),
      );
}

class AppNotification {
  final int id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  final bool read;

  AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.data,
    required this.createdAt,
    required this.read,
  });

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as int,
        type: j['type'].toString(),
        title: j['title'].toString(),
        body: (j['body'] ?? '').toString(),
        data: Map<String, dynamic>.from(j['data'] ?? {}),
        createdAt: parseDate(j['created_at']) ?? DateTime.now(),
        read: j['read_at'] != null,
      );
}

class HistoryPoint {
  final double lat;
  final double lng;
  final double? speed;
  final int? battery;
  final DateTime ts;
  HistoryPoint(this.lat, this.lng, this.speed, this.battery, this.ts);

  factory HistoryPoint.fromJson(Map<String, dynamic> j) => HistoryPoint(
        (j['lat'] as num).toDouble(),
        (j['lng'] as num).toDouble(),
        (j['speed'] as num?)?.toDouble(),
        (j['battery'] as num?)?.toInt(),
        parseDate(j['ts']) ?? DateTime.now(),
      );
}
