from django.contrib import admin

from .models import GuardianLink, PairingCode, SafetyAlert


@admin.register(GuardianLink)
class GuardianLinkAdmin(admin.ModelAdmin):
    list_display = ("guardian", "child", "child_label", "status", "child_consented_at", "created_at")
    list_filter = ("status",)
    search_fields = ("guardian__phone", "child__phone", "child_label")
    raw_id_fields = ("guardian", "child", "revoked_by")


@admin.register(SafetyAlert)
class SafetyAlertAdmin(admin.ModelAdmin):
    list_display = ("category", "risk", "source", "title", "site", "occurred_at", "handled_at")
    list_filter = ("category", "risk", "source")
    search_fields = ("title", "site")
    raw_id_fields = ("link",)


@admin.register(PairingCode)
class PairingCodeAdmin(admin.ModelAdmin):
    list_display = ("code", "guardian", "child_label", "expires_at", "used_at")
    raw_id_fields = ("guardian",)
