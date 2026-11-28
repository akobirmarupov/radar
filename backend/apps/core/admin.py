from django.contrib import admin

from .models import AppConfig, AuditLog


@admin.register(AppConfig)
class AppConfigAdmin(admin.ModelAdmin):
    list_display = ("platform", "min_version", "latest_version", "force_update", "updated_at")


@admin.register(AuditLog)
class AuditLogAdmin(admin.ModelAdmin):
    list_display = ("created_at", "actor", "action", "target_user", "ip")
    list_filter = ("action",)
    search_fields = ("actor__phone", "target_user__phone")
    readonly_fields = [f.name for f in AuditLog._meta.fields]

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False
