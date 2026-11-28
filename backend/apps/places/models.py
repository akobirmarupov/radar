from django.conf import settings
from django.contrib.gis.db import models
from django.core.validators import MaxValueValidator, MinValueValidator


class Place(models.Model):
    owner = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="places")
    circle = models.ForeignKey(
        "friends.Circle", null=True, blank=True, on_delete=models.SET_NULL, related_name="places"
    )
    name = models.CharField(max_length=64)
    icon = models.CharField(max_length=32, default="place")
    center = models.PointField(geography=True, srid=4326)
    radius_m = models.PositiveIntegerField(validators=[MinValueValidator(50), MaxValueValidator(2000)], default=150)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["created_at"]

    def __str__(self):
        return self.name


class PlaceAlert(models.Model):
    """Joy uchun har bir do'st bo'yicha alohida bildirishnoma sozlamasi."""

    place = models.ForeignKey(Place, on_delete=models.CASCADE, related_name="alerts")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="place_alerts")
    on_enter = models.BooleanField(default=True)
    on_exit = models.BooleanField(default=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["place", "user"], name="uniq_place_alert")]


class PlaceEvent(models.Model):
    ENTER, EXIT = "enter", "exit"

    place = models.ForeignKey(Place, on_delete=models.CASCADE, related_name="events")
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="place_events")
    type = models.CharField(max_length=8, choices=[(ENTER, "Kirdi"), (EXIT, "Chiqdi")])
    occurred_at = models.DateTimeField()

    class Meta:
        ordering = ["-occurred_at"]
        indexes = [models.Index(fields=["place", "user", "-occurred_at"], name="place_event_lookup")]
