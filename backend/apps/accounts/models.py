import random
import uuid

from django.contrib.auth.base_user import AbstractBaseUser, BaseUserManager
from django.contrib.auth.models import PermissionsMixin
from django.db import models
from django.utils import timezone
from django.utils.dateparse import parse_datetime

MARKER_COLORS = ["#E53935", "#8E24AA", "#3949AB", "#039BE5", "#00897B", "#7CB342", "#FB8C00", "#6D4C41"]

DEFAULT_SETTINGS = {
    "sharing_enabled": True,
    "paused_until": None,  # ISO datetime; "forever" = qo'lda yoqquncha
    "blur": False,
    "language": "uz",
    "map_provider": "google",
    "low_battery_alerts": True,
}


def random_color():
    return random.choice(MARKER_COLORS)


class UserManager(BaseUserManager):
    use_in_migrations = True

    def create_user(self, phone, password=None, **extra):
        if not phone:
            raise ValueError("phone majburiy")
        user = self.model(phone=phone, **extra)
        if password:
            user.set_password(password)
        else:
            user.set_unusable_password()
        user.save(using=self._db)
        return user

    def create_superuser(self, phone, password=None, **extra):
        extra.setdefault("is_staff", True)
        extra.setdefault("is_superuser", True)
        return self.create_user(phone, password, **extra)


class User(AbstractBaseUser, PermissionsMixin):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    phone = models.CharField(max_length=64, unique=True)
    full_name = models.CharField(max_length=120, blank=True)
    avatar = models.ImageField(upload_to="avatars/", null=True, blank=True)
    color = models.CharField(max_length=9, default=random_color)
    is_active = models.BooleanField(default=True)
    is_staff = models.BooleanField(default=False)
    created_at = models.DateTimeField(default=timezone.now)
    last_seen_at = models.DateTimeField(null=True, blank=True)
    settings = models.JSONField(default=dict, blank=True)
    deleted_at = models.DateTimeField(null=True, blank=True, db_index=True)

    objects = UserManager()

    USERNAME_FIELD = "phone"
    REQUIRED_FIELDS = []

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return self.full_name or self.phone

    def get_setting(self, key):
        return (self.settings or {}).get(key, DEFAULT_SETTINGS.get(key))

    @property
    def merged_settings(self):
        return {**DEFAULT_SETTINGS, **(self.settings or {})}

    def is_sharing_active(self, now=None) -> bool:
        """Foydalanuvchi umuman joylashuv ulashyaptimi (global kalit + vaqtincha to'xtatish)."""
        if not self.is_active or self.deleted_at:
            return False
        if not self.get_setting("sharing_enabled"):
            return False
        paused = self.get_setting("paused_until")
        if paused == "forever":
            return False
        if paused:
            dt = parse_datetime(paused) if isinstance(paused, str) else paused
            if dt and dt > (now or timezone.now()):
                return False
        return True


class Device(models.Model):
    PLATFORMS = [("android", "Android"), ("ios", "iOS")]

    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name="devices")
    device_id = models.CharField(max_length=128, blank=True, db_index=True)
    platform = models.CharField(max_length=16, choices=PLATFORMS, default="android")
    model = models.CharField(max_length=128, blank=True)
    fcm_token = models.CharField(max_length=512, blank=True, db_index=True)
    app_version = models.CharField(max_length=32, blank=True)
    last_ip = models.GenericIPAddressField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    last_used_at = models.DateTimeField(auto_now=True)
    revoked_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-last_used_at"]

    def __str__(self):
        return f"{self.user} {self.platform} {self.model}"


class OTPCode(models.Model):
    phone = models.CharField(max_length=32, db_index=True)
    code_hash = models.CharField(max_length=128)
    created_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField()
    attempts = models.PositiveSmallIntegerField(default=0)
    used = models.BooleanField(default=False)
    ip = models.GenericIPAddressField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]
