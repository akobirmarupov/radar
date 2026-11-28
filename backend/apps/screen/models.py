from django.conf import settings
from django.db import models


class ScreenConsent(models.Model):
    """owner viewer'ga o'z ekranini ko'rishga ruxsat beradi (rozilik asosida, do'stlar o'rtasida)."""

    owner = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="screen_shared_out")
    viewer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="screen_shared_in")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["owner", "viewer"], name="uniq_screen_consent")]

    def __str__(self):
        return f"{self.owner} -> {self.viewer}"
