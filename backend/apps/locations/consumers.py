import time
from collections import deque

from channels.db import database_sync_to_async
from channels.generic.websocket import AsyncJsonWebsocketConsumer
from django.conf import settings
from django.core.cache import cache
from django.utils import timezone

from .broadcast import asend_to_users, user_group

CLOSE_UNAUTHORIZED = 4401


class LocationConsumer(AsyncJsonWebsocketConsumer):
    async def connect(self):
        self.user = self.scope.get("user")
        self.group = None
        await self.accept()
        if not self.user or not self.user.is_authenticated:
            await self.close(code=CLOSE_UNAUTHORIZED)
            return
        self.token_exp = self.scope.get("token_exp")
        self.recent = deque()
        self.group = user_group(self.user.id)
        await self.channel_layer.group_add(self.group, self.channel_name)
        await self._set_online(True)
        await self.send_json({"type": "snapshot", "friends": await self._snapshot()})

    async def disconnect(self, code):
        if self.group:
            await self.channel_layer.group_discard(self.group, self.channel_name)
            await self._set_online(False)

    async def receive_json(self, content, **kwargs):
        if self.token_exp and time.time() > self.token_exp:
            await self.close(code=CLOSE_UNAUTHORIZED)
            return
        if not self._allow():
            await self.send_json({"type": "error", "code": "rate_limited"})
            return

        kind = content.get("type")
        if kind == "ping":
            await self._touch_presence()
            await self.send_json({"type": "pong"})
        elif kind == "location":
            await self._handle_location(content)
        else:
            await self.send_json({"type": "error", "code": "unknown_type"})

    async def relay(self, event):
        await self.send_json(event["payload"])

    # --- yordamchilar ---

    def _allow(self) -> bool:
        now = time.monotonic()
        while self.recent and now - self.recent[0] > 1.0:
            self.recent.popleft()
        if len(self.recent) >= settings.WS_RATE_LIMIT_PER_SEC:
            return False
        self.recent.append(now)
        return True

    async def _handle_location(self, content):
        from .serializers import PointInSerializer

        s = PointInSerializer(data=content)
        if not s.is_valid():
            await self.send_json({"type": "error", "code": "invalid_point", "fields": s.errors})
            return
        payload, viewer_ids, error = await self._ingest(s.validated_data)
        if error:
            await self.send_json({"type": "error", "code": "invalid_point", "detail": error})
            return
        await self._touch_presence()
        await self.send_json({"type": "ack", "ts": content.get("ts")})
        if payload:
            await asend_to_users(viewer_ids, payload)

    @database_sync_to_async
    def _ingest(self, data):
        from apps.friends.access import viewer_ids_of

        from .serializers import location_payload
        from .services import InvalidPoint, after_ingest, ingest_point

        self.user.refresh_from_db(fields=["settings", "is_active", "deleted_at"])
        try:
            result = ingest_point(self.user, data)
        except InvalidPoint as e:
            return None, [], str(e)
        after_ingest(self.user, result)
        if not result["latest"]:
            return None, [], None
        payload = {"type": "location.update", **location_payload(self.user, result["last"])}
        return payload, viewer_ids_of(self.user), None

    @database_sync_to_async
    def _snapshot(self):
        from apps.friends.access import viewable_users

        from .serializers import location_for_viewer

        out = []
        for u in viewable_users(self.user):
            loc = location_for_viewer(u)
            if loc:
                out.append(loc)
        return out

    @database_sync_to_async
    def _presence_targets(self):
        from apps.friends.access import viewer_ids_of

        return viewer_ids_of(self.user)

    @database_sync_to_async
    def _save_last_seen(self):
        from apps.accounts.models import User

        now = timezone.now()
        User.objects.filter(id=self.user.id).update(last_seen_at=now)
        return now

    async def _touch_presence(self):
        key = f"online:{self.user.id}"
        was_online = await database_sync_to_async(cache.get)(key)
        await database_sync_to_async(cache.set)(key, 1, settings.PRESENCE_TTL_SECONDS)
        if not was_online:
            await self._broadcast_presence(True, await self._save_last_seen())

    async def _set_online(self, online: bool):
        key = f"online:{self.user.id}"
        if online:
            await database_sync_to_async(cache.set)(key, 1, settings.PRESENCE_TTL_SECONDS)
        else:
            await database_sync_to_async(cache.delete)(key)
        await self._broadcast_presence(online, await self._save_last_seen())

    async def _broadcast_presence(self, online, last_seen):
        payload = {
            "type": "presence",
            "user_id": str(self.user.id),
            "online": online,
            "last_seen": last_seen.isoformat(),
        }
        await asend_to_users(await self._presence_targets(), payload)
