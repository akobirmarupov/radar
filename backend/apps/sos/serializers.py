from rest_framework import serializers

from apps.accounts.serializers import PublicUserSerializer

from .models import SOSEvent


class SOSCreateSerializer(serializers.Serializer):
    lat = serializers.FloatField(min_value=-90, max_value=90, required=False)
    lng = serializers.FloatField(min_value=-180, max_value=180, required=False)
    message = serializers.CharField(max_length=500, required=False, allow_blank=True)


class SOSEventSerializer(serializers.ModelSerializer):
    user = PublicUserSerializer(read_only=True)
    lat = serializers.SerializerMethodField()
    lng = serializers.SerializerMethodField()

    class Meta:
        model = SOSEvent
        fields = ["id", "user", "lat", "lng", "message", "created_at", "resolved_at"]

    def get_lat(self, obj):
        return obj.geom.y if obj.geom else None

    def get_lng(self, obj):
        return obj.geom.x if obj.geom else None
