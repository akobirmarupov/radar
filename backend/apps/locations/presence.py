"""Presence: Redis'da `online:{user_id}` kaliti, TTL 90 s (TZ 6.2).

Heartbeat (WS ping yoki yangi joylashuv nuqtasi) kalitni yangilaydi. Kalit muddati tugasa
foydalanuvchi oflayn hisoblanadi; mijozlar `last_seen` bo'yicha «5 daqiqa oldin» ko'rsatadi.
"""

from django.conf import settings
from django.core.cache import cache
from django.utils import timezone


def touch(user) -> bool:
    """Onlayn kalitini yangilaydi. Agar foydalanuvchi oldin oflayn bo'lgan bo'lsa True qaytaradi."""
    key = f"online:{user.id}"
    was_online = cache.get(key)
    cache.set(key, 1, settings.PRESENCE_TTL_SECONDS)
    now = timezone.now()
    type(user).objects.filter(id=user.id).update(last_seen_at=now)
    user.last_seen_at = now
    return not was_online


def presence_payload(user, online=True) -> dict:
    return {
        "type": "presence",
        "user_id": str(user.id),
        "online": online,
        "last_seen": (user.last_seen_at or timezone.now()).isoformat(),
    }
