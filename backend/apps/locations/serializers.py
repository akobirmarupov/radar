from django.conf import settings
from django.core.cache import cache
from rest_framework import serializers

from apps.core.geo import blur

from .models import ACTIVITIES


class PointInSerializer(serializers.Serializer):
    lat = serializers.FloatField(min_value=-90, max_value=90)
    lng = serializers.FloatField(min_value=-180, max_value=180)
    accuracy = serializers.FloatField(min_value=0, required=False, allow_null=True)
    speed = serializers.FloatField(min_value=0, required=False, allow_null=True)
    heading = serializers.FloatField(min_value=0, max_value=360, required=False, allow_null=True)
    battery = serializers.IntegerField(min_value=0, max_value=100, required=False, allow_null=True)
    charging = serializers.BooleanField(required=False, default=False)
    activity = serializers.ChoiceField(choices=[a for a, _ in ACTIVITIES], required=False, default="unknown")
    mock = serializers.BooleanField(required=False, default=False)
    ts = serializers.DateTimeField()


class BatchSerializer(serializers.Serializer):
    points = PointInSerializer(many=True)

    def validate_points(self, value):
        if not value:
            raise serializers.ValidationError("Bo'sh")
        if len(value) > settings.LOCATION_BATCH_MAX:
            raise serializers.ValidationError(f"Ko'pi bilan {settings.LOCATION_BATCH_MAX} ta nuqta")
        return value


def location_payload(user, loc) -> dict:
    """Do'stlarga yuboriladigan joylashuv (blur sozlamasi hisobga olinadi)."""
    lat, lng = loc.geom.y, loc.geom.x
    blurred = bool(user.get_setting("blur"))
    if blurred:
        lat, lng = blur(lat, lng)
    return {
        "user_id": str(user.id),
        "lat": round(lat, 6),
        "lng": round(lng, 6),
        "accuracy": None if blurred else loc.accuracy,
        "speed": None if blurred else loc.speed,
        "heading": None if blurred else loc.heading,
        "battery": loc.battery,
        "charging": loc.is_charging,
        "activity": loc.activity,
        "blurred": blurred,
        "low_confidence": loc.low_confidence,
        "ts": loc.recorded_at.isoformat(),
    }


def location_for_viewer(user) -> dict | None:
    loc = getattr(user, "last_location", None)
    if loc is None:
        from .models import LastLocation

        loc = LastLocation.objects.filter(user=user).first()
    if loc is None:
        return None
    data = location_payload(user, loc)
    data["online"] = bool(cache.get(f"online:{user.id}"))
    data["last_seen_at"] = user.last_seen_at.isoformat() if user.last_seen_at else None
    return data


class HistoryPointSerializer(serializers.Serializer):
    lat = serializers.FloatField(source="geom.y")
    lng = serializers.FloatField(source="geom.x")
    accuracy = serializers.FloatField()
    speed = serializers.FloatField()
    battery = serializers.IntegerField()
    activity = serializers.CharField()
    ts = serializers.DateTimeField(source="recorded_at")
