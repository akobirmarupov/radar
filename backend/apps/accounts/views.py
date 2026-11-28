from django.conf import settings
from django.db import transaction
from drf_spectacular.utils import extend_schema
from rest_framework import generics, mixins, status, viewsets
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken

from apps.core.exceptions import AppError
from apps.core.models import AuditLog, client_ip

from . import otp, services
from .models import Device, User
from .serializers import (
    DeviceSerializer,
    LogoutSerializer,
    MeSerializer,
    OTPRequestSerializer,
    OTPVerifySerializer,
)


class OTPRequestView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    @extend_schema(request=OTPRequestSerializer)
    def post(self, request):
        s = OTPRequestSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        phone = otp.normalize_phone(s.validated_data["phone"])
        code = otp.request_otp(phone, client_ip(request))
        return Response({"phone": phone, "expires_in": int((code.expires_at - code.created_at).total_seconds())})


class OTPVerifyView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    @extend_schema(request=OTPVerifySerializer)
    def post(self, request):
        s = OTPVerifySerializer(data=request.data)
        s.is_valid(raise_exception=True)
        phone = otp.normalize_phone(s.validated_data["phone"])
        otp.verify_otp(phone, s.validated_data["code"])

        with transaction.atomic():
            user, created = User.objects.get_or_create(phone=phone)
            if not user.is_active:
                raise AppError("user_blocked", "Hisob bloklangan", 403)
            services.upsert_device(user, s.validated_data.get("device") or {}, request)

        refresh = RefreshToken.for_user(user)
        AuditLog.log(user, "auth.login", request=request)
        return Response(
            {
                "access": str(refresh.access_token),
                "refresh": str(refresh),
                "is_new": created or not user.full_name,
                "user": MeSerializer(user, context={"request": request}).data,
            }
        )


class QuickAuthView(APIView):
    """SMS'siz kirish: telefon raqami + ism → darhol token. settings.QUICK_AUTH yoqilgan bo'lsa ishlaydi."""

    permission_classes = [AllowAny]
    authentication_classes = []

    @extend_schema(request=OTPVerifySerializer)
    def post(self, request):
        if not settings.QUICK_AUTH:
            raise AppError("quick_auth_disabled", "Oddiy kirish o'chirilgan", 403)
        phone = otp.normalize_phone(request.data.get("phone", ""))
        full_name = (request.data.get("full_name") or "").strip()[:120]
        device = request.data.get("device") or {}
        with transaction.atomic():
            user, created = User.objects.get_or_create(phone=phone)
            if not user.is_active:
                raise AppError("user_blocked", "Hisob bloklangan", 403)
            if full_name and not user.full_name:
                user.full_name = full_name
                user.save(update_fields=["full_name"])
            services.upsert_device(user, device, request)
        refresh = RefreshToken.for_user(user)
        AuditLog.log(user, "auth.quick_login", request=request)
        return Response(
            {
                "access": str(refresh.access_token),
                "refresh": str(refresh),
                "is_new": created or not user.full_name,
                "user": MeSerializer(user, context={"request": request}).data,
            }
        )


class LogoutView(APIView):
    @extend_schema(request=LogoutSerializer)
    def post(self, request):
        s = LogoutSerializer(data=request.data)
        s.is_valid(raise_exception=True)
        try:
            RefreshToken(s.validated_data["refresh"]).blacklist()
        except TokenError:
            pass
        device_id = s.validated_data.get("device_id")
        if device_id:
            from django.utils import timezone

            Device.objects.filter(user=request.user, device_id=device_id).update(
                revoked_at=timezone.now(), fcm_token=""
            )
        return Response(status=status.HTTP_204_NO_CONTENT)


class LogoutAllView(APIView):
    def post(self, request):
        services.logout_all(request.user)
        AuditLog.log(request.user, "auth.logout_all", request=request)
        return Response(status=status.HTTP_204_NO_CONTENT)


class MeView(generics.RetrieveUpdateDestroyAPIView):
    serializer_class = MeSerializer

    def get_object(self):
        return self.request.user

    def perform_update(self, serializer):
        user = serializer.save()
        if "settings" in serializer.validated_data:
            from apps.locations.broadcast import broadcast_sharing_changed

            broadcast_sharing_changed(user)

    def perform_destroy(self, instance):
        AuditLog.log(instance, "account.delete", request=self.request)
        services.delete_account(instance)


class DeviceViewSet(mixins.ListModelMixin, mixins.CreateModelMixin, mixins.DestroyModelMixin, viewsets.GenericViewSet):
    serializer_class = DeviceSerializer
    pagination_class = None

    def get_queryset(self):
        return Device.objects.filter(user=self.request.user, revoked_at__isnull=True)

    def create(self, request, *args, **kwargs):
        s = self.get_serializer(data=request.data)
        s.is_valid(raise_exception=True)
        device = services.upsert_device(request.user, s.validated_data, request)
        return Response(DeviceSerializer(device).data, status=status.HTTP_201_CREATED)

    def perform_destroy(self, instance):
        from django.utils import timezone

        instance.revoked_at = timezone.now()
        instance.fcm_token = ""
        instance.save(update_fields=["revoked_at", "fcm_token"])
