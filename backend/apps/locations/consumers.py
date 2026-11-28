import time
from collections import deque

from channels.db import database_sync_to_async
from channels.generic.websocket import AsyncJsonWebsocketConsumer
from django.conf import settings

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
        await self._touch_presence()
        await self.send_json({"type": "snapshot", "friends": await self._snapshot()})

    async def disconnect(self, code):
        if self.group:
            # Oflayn holat TTL orqali aniqlanadi: fon servisi HTTP orqali nuqta yuborishda davom etishi mumkin
            await self.channel_layer.group_discard(self.group, self.channel_name)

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
        if not self.user.is_sharing_active():
            return None, [], None  # ulashish to'xtatilgan — saqlanmaydi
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
    def _touch(self):
        from apps.friends.access import viewer_ids_of

        from .presence import presence_payload, touch

        became_online = touch(self.user)
        if not became_online:
            return None, []
        return presence_payload(self.user, True), viewer_ids_of(self.user)

    async def _touch_presence(self):
        payload, targets = await self._touch()
        if payload:
            await asend_to_users(targets, payload)
