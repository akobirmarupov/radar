from django.conf import settings
from django.db import models


class AppConfig(models.Model):
    """Ilova konfiguratsiyasi: majburiy yangilash, feature flag'lar, onboarding matnlari."""

    platform = models.CharField(max_length=16, choices=[("android", "Android"), ("ios", "iOS")], unique=True)
    min_version = models.CharField(max_length=32, default="1.0.0")
    latest_version = models.CharField(max_length=32, default="1.0.0")
    force_update = models.BooleanField(default=False)
    store_url = models.URLField(blank=True)
    feature_flags = models.JSONField(default=dict, blank=True)
    onboarding = models.JSONField(default=list, blank=True)
    privacy_policy_url = models.URLField(blank=True)
    updated_at = models.DateTimeField(auto_now=True)

    def __str__(self):
        return f"{self.platform} >= {self.min_version}"


class AuditLog(models.Model):
    actor = models.ForeignKey(settings.AUTH_USER_MODEL, null=True, on_delete=models.SET_NULL, related_name="+")
    action = models.CharField(max_length=64, db_index=True)
    target_user = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True, on_delete=models.SET_NULL, related_name="+"
    )
    data = models.JSONField(default=dict, blank=True)
    ip = models.GenericIPAddressField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"{self.created_at:%Y-%m-%d %H:%M} {self.actor_id} {self.action}"

    @classmethod
    def log(cls, actor, action, target_user=None, request=None, **data):
        ip = client_ip(request) if request is not None else None
        return cls.objects.create(actor=actor, action=action, target_user=target_user, data=data, ip=ip)


def client_ip(request):
    xff = request.META.get("HTTP_X_FORWARDED_FOR")
    if xff:
        return xff.split(",")[0].strip()
    return request.META.get("REMOTE_ADDR")
