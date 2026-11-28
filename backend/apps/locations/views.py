from datetime import timedelta

from django.conf import settings
from django.shortcuts import get_object_or_404
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from drf_spectacular.utils import OpenApiParameter, extend_schema
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User
from apps.core.exceptions import AppError
from apps.core.models import AuditLog
from apps.friends.access import can_view, viewable_users, viewer_ids_of

from .broadcast import broadcast_location, send_to_users
from .models import LocationHistory
from .presence import presence_payload, touch
from .serializers import BatchSerializer, HistoryPointSerializer, location_for_viewer
from .services import InvalidPoint, after_ingest, ingest_point


class BatchView(APIView):
    """Offline buferdan nuqtalarni yuborish (yoki WebSocket uzilganda zaxira kanal)."""

    @extend_schema(request=BatchSerializer)
    def post(self, request):
        s = BatchSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        if not request.user.is_sharing_active():
            # Ulashish to'xtatilgan: nuqtalar saqlanmaydi (maxfiylik)
            return Response({"accepted": 0, "rejected": 0, "paused": True})
        accepted, rejected, newest = 0, 0, None
        for p in sorted(s.validated_data["points"], key=lambda x: x["ts"]):
            try:
                result = ingest_point(request.user, p)
            except InvalidPoint:
                rejected += 1
                continue
            accepted += 1
            if result["latest"]:
                newest = result
        if newest is not None:
            after_ingest(request.user, newest)
            if touch(request.user):
                send_to_users(viewer_ids_of(request.user), presence_payload(request.user))
            broadcast_location(request.user, newest["last"])
        return Response({"accepted": accepted, "rejected": rejected})


class LiveView(APIView):
    """Ko'rish mumkin bo'lgan barcha do'stlarning oxirgi joylashuvi."""

    def get(self, request):
        out = []
        for u in viewable_users(request.user):
            loc = location_for_viewer(u)
            if loc:
                out.append(loc)
        return Response(out)


class HistoryView(APIView):
    MAX_POINTS = 5000

    @extend_schema(
        parameters=[OpenApiParameter("from", str), OpenApiParameter("to", str)],
        responses=HistoryPointSerializer(many=True),
    )
    def get(self, request, user_id):
        target = get_object_or_404(User, id=user_id, is_active=True)
        if not can_view(request.user, target):
            # mavjudligini oshkor qilmaslik uchun 404
            raise AppError("not_found", "Topilmadi", 404)

        now = timezone.now()
        to = parse_datetime(request.query_params.get("to") or "") or now
        frm = parse_datetime(request.query_params.get("from") or "") or (to - timedelta(days=1))
        limit = now - timedelta(days=settings.LOCATION_HISTORY_DAYS)
        frm = max(frm, limit)
        if frm > to:
            raise AppError("invalid_range", "from > to")

        qs = LocationHistory.objects.filter(user=target, recorded_at__gte=frm, recorded_at__lte=to)[: self.MAX_POINTS]
        if target.id != request.user.id:
            AuditLog.log(
                request.user,
                "history.view",
                target_user=target,
                request=request,
                frm=frm.isoformat(),
                to=to.isoformat(),
            )
        return Response(
            {
                "user_id": str(target.id),
                "from": frm,
                "to": to,
                "blurred": bool(target.get_setting("blur")) and target.id != request.user.id,
                "points": []
                if (target.get_setting("blur") and target.id != request.user.id)
                else HistoryPointSerializer(qs, many=True).data,
            }
        )
