import logging

from django.db import transaction

from .models import Notification

logger = logging.getLogger(__name__)

BATTERY_THRESHOLDS = (15, 5)


def notify(user, type_: str, title: str, body: str = "", data: dict | None = None, push=True, high_priority=False):
    data = data or {}
    n = Notification.objects.create(user=user, type=type_, title=title, body=body, data=data)

    from apps.locations.broadcast import send_to_users

    payload = {
        "type": "notification",
        "id": n.id,
        "kind": type_,
        "title": title,
        "body": body,
        "data": data,
        "created_at": n.created_at.isoformat(),
    }
    try:
        send_to_users([user.id], payload)
    except Exception:  # WS xatosi asosiy oqimni buzmasligi kerak
        logger.exception("WS notify xatosi")

    if push:
        from .tasks import push_to_user

        transaction.on_commit(
            lambda: push_to_user.delay(str(user.id), title, body, {"type": type_, **data}, high_priority)
        )
    return n


def notify_low_battery(user, prev, cur, charging):
    if cur is None or prev is None or charging:
        return
    crossed = [t for t in BATTERY_THRESHOLDS if prev > t >= cur]
    if not crossed:
        return
    from apps.friends.access import viewers_of

    name = user.full_name or user.phone
    for viewer in viewers_of(user):
        if viewer.get_setting("low_battery_alerts"):
            notify(
                viewer,
                "low_battery",
                "Past batareya",
                f"{name}: batareya {cur}%",
                {"user_id": str(user.id), "battery": cur},
            )
