"""FCM push. FIREBASE_CREDENTIALS bo'lmasa — jim o'tkazib yuboriladi."""

import logging

from django.conf import settings

logger = logging.getLogger(__name__)
_app = None


def _firebase():
    global _app
    if _app is not None:
        return _app
    if not settings.FIREBASE_CREDENTIALS:
        return None
    import firebase_admin
    from firebase_admin import credentials

    _app = firebase_admin.initialize_app(credentials.Certificate(settings.FIREBASE_CREDENTIALS))
    return _app


def send_push(tokens: list[str], title: str, body: str, data: dict, high_priority=False) -> int:
    app = _firebase()
    if app is None or not tokens:
        return 0
    from firebase_admin import messaging

    msg = messaging.MulticastMessage(
        tokens=tokens,
        notification=messaging.Notification(title=title, body=body),
        data={k: str(v) for k, v in data.items()},
        android=messaging.AndroidConfig(priority="high" if high_priority else "normal"),
    )
    try:
        resp = messaging.send_each_for_multicast(msg, app=app)
    except Exception:
        logger.exception("FCM xatosi")
        return 0
    # yaroqsiz tokenlarni tozalash
    from apps.accounts.models import Device

    bad = [tokens[i] for i, r in enumerate(resp.responses) if not r.success]
    if bad:
        Device.objects.filter(fcm_token__in=bad).update(fcm_token="")
    return resp.success_count


def send_silent_wakeup(tokens: list[str]) -> int:
    """Tizim ilovani o'chirib qo'ysa — silent push orqali qayta uyg'otish (TZ 3.3)."""
    app = _firebase()
    if app is None or not tokens:
        return 0
    from firebase_admin import messaging

    msg = messaging.MulticastMessage(
        tokens=tokens, data={"type": "wakeup"}, android=messaging.AndroidConfig(priority="high")
    )
    try:
        return messaging.send_each_for_multicast(msg, app=app).success_count
    except Exception:
        logger.exception("FCM xatosi")
        return 0
