from rest_framework import serializers

from .models import AppConfig


class AppConfigSerializer(serializers.ModelSerializer):
    class Meta:
        model = AppConfig
        fields = [
            "platform",
            "min_version",
            "latest_version",
            "force_update",
            "store_url",
            "feature_flags",
            "onboarding",
            "privacy_policy_url",
        ]
