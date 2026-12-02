from django.db.models import Q
from django.utils import timezone
from drf_spectacular.utils import extend_schema
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.core.exceptions import AppError

from .models import GuardianLink, PairingCode, SafetyAlert
from .serializers import (
    CreateAlertSerializer,
    GuardianLinkSerializer,
    PairingCodeSerializer,
    RedeemSerializer,
    SafetyAlertSerializer,
)
from .services import create_pairing_code, record_alert, redeem_pairing_code, revoke_link


class PairingCodeView(APIView):
    """Ota-ona: bolani ulash uchun vaqtincha kod yaratadi."""

    @extend_schema(responses=PairingCodeSerializer)
    def post(self, request):
        label = (request.data or {}).get("child_label", "")
        code = create_pairing_code(request.user, label)
        return Response(PairingCodeSerializer(code).data, status=201)


class RedeemView(APIView):
    """Bola: o'z telefonida kodni kiritib, ochiq rozilik bilan ulanadi."""

    @extend_schema(request=RedeemSerializer, responses=GuardianLinkSerializer)
    def post(self, request):
        ser = RedeemSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        link = redeem_pairing_code(request.user, ser.validated_data["code"], ser.validated_data["consent"])
        return Response(GuardianLinkSerializer(link, context={"request": request}).data, status=201)


class LinkListView(APIView):
    """Mening bog'lanishlarim: ota-ona bo'lsam — bolalarim, bola bo'lsam — meni kim nazorat qiladi (shaffoflik)."""

    def get(self, request):
        role = request.query_params.get("role")
        qs = GuardianLink.objects.filter(status=GuardianLink.ACTIVE).select_related("guardian", "child")
        if role == "guardian":
            qs = qs.filter(guardian=request.user)
        elif role == "child":
            qs = qs.filter(child=request.user)
        else:
            qs = qs.filter(Q(guardian=request.user) | Q(child=request.user))
        data = GuardianLinkSerializer(qs, many=True, context={"request": request}).data
        return Response(data)


class LinkDetailView(APIView):
    def _get(self, request, link_id):
        link = GuardianLink.objects.filter(id=link_id).first()
        if not link or request.user.id not in (link.guardian_id, link.child_id):
            raise AppError("not_found", "Topilmadi", 404)
        return link

    def patch(self, request, link_id):
        """Ota-ona qaysi toifalarda ogohlantirish olishini sozlaydi."""
        link = self._get(request, link_id)
        if link.guardian_id != request.user.id:
            raise AppError("forbidden", "Faqat ota-ona sozlay oladi", 403)
        cats = request.data.get("alert_categories")
        if isinstance(cats, list):
            valid = {c for c, _ in SafetyAlert.CATEGORIES}
            link.alert_categories = [c for c in cats if c in valid]
            link.save(update_fields=["alert_categories"])
        return Response(GuardianLinkSerializer(link, context={"request": request}).data)

    def delete(self, request, link_id):
        """Nazoratni uzish — har ikki tomon (jumladan bola) istalgan vaqtda qila oladi."""
        link = self._get(request, link_id)
        if link.status == GuardianLink.ACTIVE:
            revoke_link(link, request.user)
        return Response(status=status.HTTP_204_NO_CONTENT)


class SupervisionView(APIView):
    """Bola: meni hozir kim nazorat qilyapti? (telefondagi ko'rinadigan bildirishnoma uchun)."""

    def get(self, request):
        qs = GuardianLink.objects.filter(child=request.user, status=GuardianLink.ACTIVE).select_related("guardian")
        guardians = [
            {
                "link_id": str(link.id),
                "guardian": {
                    "id": str(link.guardian_id),
                    "name": link.guardian.full_name or link.guardian.phone,
                },
                "since": link.child_consented_at,
            }
            for link in qs
        ]
        return Response({"supervised": bool(guardians), "guardians": guardians})


class AlertListCreateView(APIView):
    """GET — ota-ona bolalarining ogohlantirishlarini ko'radi. POST — bola telefoni hodisani yuboradi."""

    def get(self, request):
        links = GuardianLink.objects.filter(guardian=request.user).values_list("id", flat=True)
        qs = SafetyAlert.objects.filter(link_id__in=list(links)).select_related("link", "link__child")
        if request.query_params.get("unhandled") == "1":
            qs = qs.filter(handled_at__isnull=True)
        if cat := request.query_params.get("category"):
            qs = qs.filter(category=cat)
        return Response(SafetyAlertSerializer(qs[:200], many=True).data)

    def post(self, request):
        ser = CreateAlertSerializer(data=request.data)
        ser.is_valid(raise_exception=True)
        data = ser.validated_data
        link = GuardianLink.objects.filter(id=data.pop("link"), status=GuardianLink.ACTIVE).first()
        # Faqat o'z nazoratchisiga yubora oladi (bola o'z telefonidan)
        if not link or link.child_id != request.user.id:
            raise AppError("not_found", "Bog'lanish topilmadi", 404)
        alert = record_alert(link, **data)
        return Response(SafetyAlertSerializer(alert).data, status=201)


class AlertHandledView(APIView):
    def post(self, request, alert_id):
        alert = SafetyAlert.objects.filter(id=alert_id, link__guardian=request.user).first()
        if not alert:
            raise AppError("not_found", "Topilmadi", 404)
        if not alert.handled_at:
            alert.handled_at = timezone.now()
            alert.save(update_fields=["handled_at"])
        return Response(SafetyAlertSerializer(alert).data)


class PairingPreviewView(APIView):
    """Bola rozilik berishdan OLDIN kodni egasini (ota-onani) ko'radi — informed consent."""

    def get(self, request, code):
        pc = PairingCode.objects.filter(code=(code or "").upper()).select_related("guardian").first()
        if not pc or not pc.is_valid():
            raise AppError("invalid_code", "Kod noto'g'ri yoki muddati o'tgan", 404)
        g = pc.guardian
        return Response(
            {
                "guardian_name": g.full_name or g.phone,
                "child_label": pc.child_label,
            }
        )
