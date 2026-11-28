from django.core.cache import cache
from django.utils.dateparse import parse_datetime
from rest_framework import serializers

from .models import DEFAULT_SETTINGS, Device, User

ALLOWED_LANGS = {"uz", "ru", "en"}
ALLOWED_MAPS = {"google", "yandex", "osm"}


def is_online(user_id) -> bool:
    return bool(cache.get(f"online:{user_id}"))


class PublicUserSerializer(serializers.ModelSerializer):
    avatar = serializers.ImageField(read_only=True)
    online = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = ["id", "full_name", "phone", "avatar", "color", "last_seen_at", "online"]

    def get_online(self, obj):
        return is_online(obj.id)


class MeSerializer(serializers.ModelSerializer):
    settings = serializers.JSONField(required=False)

    class Meta:
        model = User
        fields = ["id", "phone", "full_name", "avatar", "color", "created_at", "last_seen_at", "settings"]
        read_only_fields = ["id", "phone", "created_at", "last_seen_at"]

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data["settings"] = instance.merged_settings
        data["sharing_active"] = instance.is_sharing_active()
        return data

    def validate_color(self, value):
        if not (value.startswith("#") and len(value) in (7, 9)):
            raise serializers.ValidationError("Rang #RRGGBB formatida bo'lsin")
        return value

    def validate_settings(self, value):
        if not isinstance(value, dict):
            raise serializers.ValidationError("Obyekt bo'lishi kerak")
        unknown = set(value) - set(DEFAULT_SETTINGS)
        if unknown:
            raise serializers.ValidationError(f"Noma'lum kalitlar: {', '.join(sorted(unknown))}")
        if "language" in value and value["language"] not in ALLOWED_LANGS:
            raise serializers.ValidationError("language: uz | ru | en")
        if "map_provider" in value and value["map_provider"] not in ALLOWED_MAPS:
            raise serializers.ValidationError("map_provider: google | yandex | osm")
        for key in ("sharing_enabled", "blur", "low_battery_alerts"):
            if key in value and not isinstance(value[key], bool):
                raise serializers.ValidationError(f"{key}: true/false")
        paused = value.get("paused_until")
        if paused not in (None, "forever") and not (isinstance(paused, str) and parse_datetime(paused)):
            raise serializers.ValidationError("paused_until: ISO sana, 'forever' yoki null")
        return value

    def update(self, instance, validated_data):
        new_settings = validated_data.pop("settings", None)
        if new_settings is not None:
            instance.settings = {**(instance.settings or {}), **new_settings}
        return super().update(instance, validated_data)


class OTPRequestSerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=32)


class DeviceInfoSerializer(serializers.Serializer):
    device_id = serializers.CharField(max_length=128, required=False, allow_blank=True)
    platform = serializers.ChoiceField(choices=["android", "ios"], required=False, default="android")
    model = serializers.CharField(max_length=128, required=False, allow_blank=True)
    app_version = serializers.CharField(max_length=32, required=False, allow_blank=True)
    fcm_token = serializers.CharField(max_length=512, required=False, allow_blank=True)


class OTPVerifySerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=32)
    code = serializers.CharField(max_length=10)
    device = DeviceInfoSerializer(required=False)


class DeviceSerializer(serializers.ModelSerializer):
    class Meta:
        model = Device
        fields = ["id", "device_id", "platform", "model", "fcm_token", "app_version", "created_at", "last_used_at"]
        read_only_fields = ["id", "created_at", "last_used_at"]


class LogoutSerializer(serializers.Serializer):
    refresh = serializers.CharField()
    device_id = serializers.CharField(required=False, allow_blank=True)
