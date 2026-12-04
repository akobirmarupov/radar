from rest_framework import serializers

from .models import CapturedMessage


class CapturedMessageInSerializer(serializers.Serializer):
    """Qurilma yuboradigan bitta ushlangan xabar."""

    source_app = serializers.CharField(max_length=40)
    sender = serializers.CharField(max_length=200, allow_blank=True, required=False, default="")
    text = serializers.CharField(max_length=4000, allow_blank=True, required=False, default="", trim_whitespace=False)
    posted_at = serializers.DateTimeField(required=False)
    dedup_key = serializers.CharField(max_length=80, allow_blank=True, required=False, default="")


class BatchInSerializer(serializers.Serializer):
    items = CapturedMessageInSerializer(many=True)


class CapturedMessageSerializer(serializers.ModelSerializer):
    class Meta:
        model = CapturedMessage
        fields = ["id", "source_app", "sender", "text", "posted_at", "created_at"]
