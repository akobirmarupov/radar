from rest_framework import serializers

from apps.accounts.serializers import PublicUserSerializer

from .models import GuardianLink, PairingCode, SafetyAlert


class PairingCodeSerializer(serializers.ModelSerializer):
    class Meta:
        model = PairingCode
        fields = ["code", "child_label", "expires_at", "created_at"]
        read_only_fields = fields


class GuardianLinkSerializer(serializers.ModelSerializer):
    role = serializers.SerializerMethodField()
    guardian = PublicUserSerializer(read_only=True)
    child = PublicUserSerializer(read_only=True)
    unhandled_alerts = serializers.SerializerMethodField()

    class Meta:
        model = GuardianLink
        fields = [
            "id",
            "role",
            "status",
            "guardian",
            "child",
            "child_label",
            "alert_categories",
            "child_consented_at",
            "created_at",
            "unhandled_alerts",
        ]

    def get_role(self, obj):
        return obj.role_of(self.context["request"].user)

    def get_unhandled_alerts(self, obj):
        # Faqat ota-ona uchun ma'noli
        if obj.guardian_id != self.context["request"].user.id:
            return 0
        return obj.alerts.filter(handled_at__isnull=True).count()


class RedeemSerializer(serializers.Serializer):
    code = serializers.CharField(max_length=8)
    consent = serializers.BooleanField()


class SafetyAlertSerializer(serializers.ModelSerializer):
    category_label = serializers.CharField(source="get_category_display", read_only=True)
    child_label = serializers.SerializerMethodField()

    class Meta:
        model = SafetyAlert
        fields = [
            "id",
            "link",
            "category",
            "category_label",
            "source",
            "risk",
            "title",
            "site",
            "snippet",
            "occurred_at",
            "created_at",
            "handled_at",
            "child_label",
        ]
        read_only_fields = ["id", "created_at", "handled_at", "category_label", "child_label"]

    def get_child_label(self, obj):
        return obj.link.child_label or obj.link.child.full_name or obj.link.child.phone


class CreateAlertSerializer(serializers.ModelSerializer):
    link = serializers.UUIDField()

    class Meta:
        model = SafetyAlert
        fields = ["link", "category", "source", "risk", "title", "site", "snippet", "occurred_at"]
