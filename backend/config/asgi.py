import os

from django.core.asgi import get_asgi_application

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django_asgi_app = get_asgi_application()

from channels.routing import ProtocolTypeRouter, URLRouter  # noqa: E402
from django.contrib.staticfiles.handlers import ASGIStaticFilesHandler  # noqa: E402

from apps.locations.middleware import JWTAuthMiddleware  # noqa: E402
from apps.locations.routing import websocket_urlpatterns  # noqa: E402

# Daphne (ASGI) statik fayllarni o'zi bermaydi; admin paneli CSS'i uchun
# Django'ning o'z static handler'iga o'raymiz (DEBUG=0 da ham ishlaydi, qo'shimcha kutubxonasiz).
application = ProtocolTypeRouter(
    {
        "http": ASGIStaticFilesHandler(django_asgi_app),
        "websocket": JWTAuthMiddleware(URLRouter(websocket_urlpatterns)),
    }
)
