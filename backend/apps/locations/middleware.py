from urllib.parse import parse_qs

from channels.db import database_sync_to_async
from channels.middleware import BaseMiddleware
from django.contrib.auth.models import AnonymousUser
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import AccessToken


@database_sync_to_async
def _user_from_token(raw):
    from apps.accounts.models import User

    try:
        token = AccessToken(raw)
    except TokenError:
        return AnonymousUser(), None
    user = User.objects.filter(id=token["user_id"], is_active=True).first()
    if user is None:
        return AnonymousUser(), None
    return user, token["exp"]


class JWTAuthMiddleware(BaseMiddleware):
    """Token query string'da: wss://.../ws/location/?token=<JWT>"""

    async def __call__(self, scope, receive, send):
        qs = parse_qs(scope.get("query_string", b"").decode())
        raw = (qs.get("token") or [None])[0]
        scope["user"], scope["token_exp"] = (AnonymousUser(), None)
        if raw:
            scope["user"], scope["token_exp"] = await _user_from_token(raw)
        return await super().__call__(scope, receive, send)
