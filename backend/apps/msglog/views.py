from django.shortcuts import get_object_or_404
from django.utils import timezone
from drf_spectacular.utils import OpenApiParameter, extend_schema
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User
from apps.core.exceptions import AppError
from apps.core.models import AuditLog
from apps.guardian.models import GuardianLink

from .models import CapturedMessage
from .serializers import BatchInSerializer, CapturedMessageSerializer


def is_supervised_child(user) -> bool:
    """Foydalanuvchi kamida bitta ota-ona nazorati (ACTIVE) ostidami?"""
    return GuardianLink.objects.filter(child=user, status=GuardianLink.ACTIVE).exists()


def is_guardian_of(guardian, child) -> bool:
    return GuardianLink.objects.filter(
        guardian=guardian, child=child, status=GuardianLink.ACTIVE
    ).exists()


class IngestView(APIView):
    """Bolaning qurilmasi o'zi ushlagan xabarlarni yuboradi (request.user = bolaning o'zi).

    Faqat foydalanuvchi nazorat ostida bo'lsa (ACTIVE GuardianLink) saqlanadi.
    """

    @extend_schema(request=BatchInSerializer, responses=None)
    def post(self, request):
        if not is_supervised_child(request.user):
            raise AppError("not_supervised", "Nazorat faol emas", 403)

        s = BatchInSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        items = s.validated_data["items"]

        objs = []
        seen = set()
        for it in items:
            key = (it.get("dedup_key") or "").strip()
            if key:
                if key in seen:
                    continue
                if CapturedMessage.objects.filter(child=request.user, dedup_key=key).exists():
                    continue
                seen.add(key)
            objs.append(
                CapturedMessage(
                    child=request.user,
                    source_app=it["source_app"][:40],
                    sender=(it.get("sender") or "")[:200],
                    text=it.get("text") or "",
                    posted_at=it.get("posted_at") or timezone.now(),
                    dedup_key=key[:80],
                )
            )
        if objs:
            CapturedMessage.objects.bulk_create(objs)
        return Response({"saved": len(objs)}, status=201)


class ChildMessagesView(APIView):
    """Ota-ona nazoratdagi bolaning ushlangan xabarlarini ko'radi.

    Ruxsat: so'rovchi va bola orasida ACTIVE GuardianLink bo'lishi shart.
    Talab bo'yicha (ota-ona "xabarlarni ko'rish" tugmasini bosganda) chaqiriladi.
    """

    MAX = 500

    @extend_schema(
        parameters=[
            OpenApiParameter("app", str, description="Ilova bo'yicha filtr: telegram, whatsapp ..."),
            OpenApiParameter("limit", int),
        ],
        responses=CapturedMessageSerializer(many=True),
    )
    def get(self, request, child_id):
        child = get_object_or_404(User, id=child_id, is_active=True)
        if not is_guardian_of(request.user, child):
            # mavjudligini oshkor qilmaslik uchun 404
            raise AppError("not_found", "Topilmadi", 404)

        qs = CapturedMessage.objects.filter(child=child)
        app = request.query_params.get("app")
        if app:
            qs = qs.filter(source_app=app)
        try:
            limit = min(int(request.query_params.get("limit", 100)), self.MAX)
        except (TypeError, ValueError):
            limit = 100
        qs = qs[: max(1, limit)]

        AuditLog.log(request.user, "messages.view", target_user=child, request=request, app=app or "all")
        return Response(
            {
                "child_id": str(child.id),
                "messages": CapturedMessageSerializer(qs, many=True).data,
            }
        )
