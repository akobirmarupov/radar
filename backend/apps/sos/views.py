from django.db.models import Q
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.core.exceptions import AppError
from apps.core.geo import make_point
from apps.locations.broadcast import send_to_users
from apps.locations.models import LastLocation
from apps.notifications.services import notify

from .models import SOSEvent
from .serializers import SOSCreateSerializer, SOSEventSerializer
from .services import sos_recipients


class SOSView(APIView):
    def get(self, request):
        """Faol SOS'lar: o'zimniki va do'stlarniki."""
        ids = [u.id for u in sos_recipients(request.user)] + [request.user.id]
        qs = SOSEvent.objects.filter(Q(user_id__in=ids), resolved_at__isnull=True).select_related("user")[:50]
        return Response(SOSEventSerializer(qs, many=True, context={"request": request}).data)

    @extend_schema(request=SOSCreateSerializer)
    def post(self, request):
        s = SOSCreateSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        d = s.validated_data
        geom = None
        if "lat" in d and "lng" in d:
            geom = make_point(d["lat"], d["lng"])
        else:
            last = LastLocation.objects.filter(user=request.user).first()
            geom = last.geom if last else None
        ev = SOSEvent.objects.create(user=request.user, geom=geom, message=d.get("message", ""))

        name = request.user.full_name or request.user.phone
        recipients = sos_recipients(request.user)
        payload = {
            "type": "sos",
            "id": ev.id,
            "user_id": str(request.user.id),
            "lat": geom.y if geom else None,
            "lng": geom.x if geom else None,
            "message": ev.message,
        }
        send_to_users([u.id for u in recipients], payload)
        for u in recipients:
            notify(
                u,
                "sos",
                f"SOS: {name}",
                ev.message or "Yordam kerak!",
                {"sos_id": ev.id, "user_id": str(request.user.id)},
                high_priority=True,
            )
        return Response(SOSEventSerializer(ev, context={"request": request}).data, status=status.HTTP_201_CREATED)


class SOSResolveView(APIView):
    def post(self, request, pk):
        ev = SOSEvent.objects.filter(pk=pk, user=request.user).first()
        if ev is None:
            raise AppError("not_found", "Topilmadi", 404)
        if not ev.resolved_at:
            ev.resolved_at = timezone.now()
            ev.save(update_fields=["resolved_at"])
            send_to_users(
                [u.id for u in sos_recipients(request.user)],
                {"type": "sos.resolved", "id": ev.id, "user_id": str(request.user.id)},
            )
        return Response(SOSEventSerializer(ev, context={"request": request}).data)


class SafeArrivalView(APIView):
    """«Xavfsiz yetib keldim» tugmasi."""

    def post(self, request):
        from apps.friends.access import viewers_of

        name = request.user.full_name or request.user.phone
        for u in viewers_of(request.user) or sos_recipients(request.user):
            notify(u, "safe", "Xavfsiz yetib keldi", f"{name} xavfsiz yetib keldi", {"user_id": str(request.user.id)})
        return Response(status=status.HTTP_204_NO_CONTENT)
