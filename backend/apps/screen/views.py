from django.http import HttpResponse
from drf_spectacular.utils import extend_schema
from rest_framework import status
from rest_framework.parsers import BaseParser
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User
from apps.accounts.serializers import PublicUserSerializer
from apps.core.exceptions import AppError
from apps.core.models import AuditLog
from apps.friends.access import are_friends
from apps.locations.broadcast import send_to_users

from .models import ScreenConsent
from .services import MAX_FRAME_BYTES, frame_meta, get_frame, save_frame


class JPEGParser(BaseParser):
    media_type = "image/jpeg"

    def parse(self, stream, media_type=None, parser_context=None):
        return stream.read()


class FrameUploadView(APIView):
    """Kuzatilayotgan qurilma ekran kadrini (JPEG) yuboradi."""

    parser_classes = [JPEGParser]

    def post(self, request):
        data = request.data if isinstance(request.data, (bytes, bytearray)) else b""
        if not data:
            raise AppError("empty_frame", "Kadr bo'sh")
        if len(data) > MAX_FRAME_BYTES:
            raise AppError("frame_too_large", "Kadr juda katta")
        save_frame(request.user.id, bytes(data))
        # Ko'ruvchilarni xabardor qilish (ular yangi kadrni yuklab oladi)
        viewer_ids = list(ScreenConsent.objects.filter(owner=request.user).values_list("viewer_id", flat=True))
        if viewer_ids:
            send_to_users(viewer_ids, {"type": "screen.frame", "user_id": str(request.user.id)})
        return Response(status=status.HTTP_204_NO_CONTENT)


class FrameView(APIView):
    """Ko'ruvchi do'stining oxirgi ekran kadrini oladi (ruxsat bo'lsa)."""

    def get(self, request, user_id):
        is_self = str(request.user.id) == str(user_id)
        allowed = is_self or ScreenConsent.objects.filter(owner_id=user_id, viewer=request.user).exists()
        if not allowed:
            raise AppError("not_found", "Topilmadi", 404)
        data = get_frame(user_id)
        if data is None:
            return Response({"code": "no_frame", "detail": "Hozircha kadr yo'q"}, status=404)
        resp = HttpResponse(bytes(data), content_type="image/jpeg")
        resp["Cache-Control"] = "no-store"
        return resp


class ScreenStatusView(APIView):
    """Do'stning ekrani hozir uzatilyaptimi (oxirgi kadr yangimi)."""

    def get(self, request, user_id):
        allowed = (
            str(request.user.id) == str(user_id)
            or ScreenConsent.objects.filter(owner_id=user_id, viewer=request.user).exists()
        )
        if not allowed:
            raise AppError("not_found", "Topilmadi", 404)
        meta = frame_meta(user_id)
        return Response({"active": meta is not None, "ts": meta.get("ts") if meta else None})


class ConsentView(APIView):
    """Men kimga ekranimni ko'rsatishga ruxsat berganman / kim menga ruxsat bergan."""

    def get(self, request):
        out_ids = ScreenConsent.objects.filter(owner=request.user).values_list("viewer_id", flat=True)
        in_ids = ScreenConsent.objects.filter(viewer=request.user).values_list("owner_id", flat=True)
        shared_with = User.objects.filter(id__in=out_ids, is_active=True)
        can_view = User.objects.filter(id__in=in_ids, is_active=True)
        ctx = {"request": request}
        return Response(
            {
                "shared_with": PublicUserSerializer(shared_with, many=True, context=ctx).data,
                "can_view": PublicUserSerializer(can_view, many=True, context=ctx).data,
            }
        )

    @extend_schema(request={"application/json": {"type": "object"}})
    def post(self, request):
        viewer_id = request.data.get("user_id")
        enabled = bool(request.data.get("enabled"))
        viewer = User.objects.filter(id=viewer_id, is_active=True).first()
        if viewer is None or viewer.id == request.user.id:
            raise AppError("bad_user", "Foydalanuvchi topilmadi")
        if not are_friends(request.user, viewer):
            raise AppError("not_friends", "Avval do'st bo'lish kerak")
        if enabled:
            ScreenConsent.objects.get_or_create(owner=request.user, viewer=viewer)
            AuditLog.log(request.user, "screen.consent_on", target_user=viewer, request=request)
        else:
            ScreenConsent.objects.filter(owner=request.user, viewer=viewer).delete()
            AuditLog.log(request.user, "screen.consent_off", target_user=viewer, request=request)
        return Response({"enabled": enabled})
