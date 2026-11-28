from rest_framework import serializers

from apps.accounts.models import User
from apps.accounts.serializers import PublicUserSerializer
from apps.core.geo import make_point
from apps.friends.access import are_friends

from .models import Place, PlaceAlert, PlaceEvent


class PlaceAlertSerializer(serializers.ModelSerializer):
    user_id = serializers.UUIDField(source="user.id")

    class Meta:
        model = PlaceAlert
        fields = ["user_id", "on_enter", "on_exit"]


class PlaceSerializer(serializers.ModelSerializer):
    lat = serializers.FloatField(min_value=-90, max_value=90, write_only=True)
    lng = serializers.FloatField(min_value=-180, max_value=180, write_only=True)
    alerts = PlaceAlertSerializer(many=True, required=False)

    class Meta:
        model = Place
        fields = ["id", "name", "icon", "lat", "lng", "radius_m", "circle", "alerts", "created_at"]
        read_only_fields = ["id", "created_at"]

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data["lat"] = instance.center.y
        data["lng"] = instance.center.x
        return data

    def validate_radius_m(self, v):
        if not 50 <= v <= 2000:
            raise serializers.ValidationError("50–2000 m")
        return v

    def validate_circle(self, circle):
        if circle and not circle.members.filter(user=self.context["request"].user).exists():
            raise serializers.ValidationError("Circle topilmadi")
        return circle

    def validate_alerts(self, alerts):
        me = self.context["request"].user
        for a in alerts:
            u = User.objects.filter(id=a["user"]["id"]).first()
            if u is None or not are_friends(me, u):
                raise serializers.ValidationError("Faqat do'stlar uchun bildirishnoma sozlash mumkin")
            a["user"] = u
        return alerts

    def _save_alerts(self, place, alerts):
        if alerts is None:
            return
        place.alerts.exclude(user__in=[a["user"] for a in alerts]).delete()
        for a in alerts:
            PlaceAlert.objects.update_or_create(
                place=place,
                user=a["user"],
                defaults={"on_enter": a.get("on_enter", True), "on_exit": a.get("on_exit", True)},
            )

    def create(self, validated):
        alerts = validated.pop("alerts", None)
        validated["center"] = make_point(validated.pop("lat"), validated.pop("lng"))
        place = Place.objects.create(**validated)
        self._save_alerts(place, alerts)
        return place

    def update(self, instance, validated):
        alerts = validated.pop("alerts", None)
        if "lat" in validated or "lng" in validated:
            lat = validated.pop("lat", instance.center.y)
            lng = validated.pop("lng", instance.center.x)
            instance.center = make_point(lat, lng)
        for k, v in validated.items():
            setattr(instance, k, v)
        instance.save()
        self._save_alerts(instance, alerts)
        return instance


class PlaceEventSerializer(serializers.ModelSerializer):
    user = PublicUserSerializer(read_only=True)

    class Meta:
        model = PlaceEvent
        fields = ["id", "user", "type", "occurred_at"]
