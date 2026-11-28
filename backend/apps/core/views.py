from django.db.models import Q
from drf_spectacular.utils import OpenApiParameter, extend_schema
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import AppConfig, AuditLog
from .serializers import AppConfigSerializer


class AppConfigView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    @extend_schema(parameters=[OpenApiParameter("platform", str, enum=["android", "ios"])])
    def get(self, request):
        platform = request.query_params.get("platform", "android")
        cfg = AppConfig.objects.filter(platform=platform).first() or AppConfig(platform=platform)
        from django.conf import settings as dj_settings

        data = AppConfigSerializer(cfg).data
        data["quick_auth"] = dj_settings.QUICK_AUTH
        return Response(data)


class WhoSeesMeView(APIView):
    """«Kim mening joylashuvimni ko'ryapti» (TZ 3.8)."""

    def get(self, request):
        from apps.accounts.serializers import PublicUserSerializer
        from apps.friends.access import viewers_of

        viewers = viewers_of(request.user)
        recent = (
            AuditLog.objects.filter(target_user=request.user, action="history.view")
            .filter(~Q(actor=request.user))
            .select_related("actor")[:50]
        )
        return Response(
            {
                "viewers": PublicUserSerializer(viewers, many=True, context={"request": request}).data,
                "history_views": [
                    {
                        "user": PublicUserSerializer(a.actor, context={"request": request}).data if a.actor else None,
                        "at": a.created_at,
                    }
                    for a in recent
                ],
            }
        )
