"""WebSocket guruhlariga xabar tarqatish. Har bir ulanish `u.<user_id>` guruhiga qo'shiladi."""

from asgiref.sync import async_to_sync
from channels.layers import get_channel_layer


def user_group(user_id) -> str:
    return f"u.{user_id}"


async def asend_to_users(user_ids, payload: dict):
    layer = get_channel_layer()
    if layer is None:
        return
    for uid in user_ids:
        await layer.group_send(user_group(uid), {"type": "relay", "payload": payload})


def send_to_users(user_ids, payload: dict):
    user_ids = list(user_ids)
    if user_ids:
        async_to_sync(asend_to_users)(user_ids, payload)


def broadcast_location(user, last):
    from apps.friends.access import viewer_ids_of

    from .serializers import location_payload

    payload = {"type": "location.update", **location_payload(user, last)}
    send_to_users(viewer_ids_of(user), payload)


def broadcast_sharing_changed(user, extra_user_ids=()):
    """Ulashish holati o'zgardi -> tegishli mijozlar do'stlar ro'yxatini qayta yuklaydi."""
    from django.db.models import Q

    from apps.friends.models import Friendship

    ids = {user.id, *extra_user_ids}
    rows = Friendship.objects.filter(Q(from_user=user) | Q(to_user=user)).values_list("from_user_id", "to_user_id")
    for a, b in rows:
        ids.update((a, b))
    send_to_users(ids, {"type": "friends.changed"})
