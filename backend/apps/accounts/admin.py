from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as BaseUserAdmin

from .models import Device, OTPCode, User


class DeviceInline(admin.TabularInline):
    model = Device
    extra = 0
    readonly_fields = ("platform", "model", "app_version", "last_ip", "created_at", "last_used_at", "revoked_at")
    exclude = ("fcm_token",)


@admin.register(User)
class UserAdmin(BaseUserAdmin):
    ordering = ("-created_at",)
    list_display = ("phone", "full_name", "is_active", "created_at", "last_seen_at")
    list_filter = ("is_active", "is_staff")
    search_fields = ("phone", "full_name")
    readonly_fields = ("id", "created_at", "last_seen_at", "deleted_at")
    inlines = [DeviceInline]
    actions = ["block_users", "unblock_users"]
    fieldsets = (
        (None, {"fields": ("id", "phone", "password")}),
        ("Profil", {"fields": ("full_name", "avatar", "color", "settings")}),
        ("Holat", {"fields": ("is_active", "is_staff", "is_superuser", "created_at", "last_seen_at", "deleted_at")}),
        ("Ruxsatlar", {"fields": ("groups", "user_permissions")}),
    )
    add_fieldsets = ((None, {"classes": ("wide",), "fields": ("phone", "password1", "password2")}),)

    @admin.action(description="Bloklash")
    def block_users(self, request, queryset):
        queryset.update(is_active=False)

    @admin.action(description="Blokdan chiqarish")
    def unblock_users(self, request, queryset):
        queryset.update(is_active=True)


@admin.register(OTPCode)
class OTPCodeAdmin(admin.ModelAdmin):
    list_display = ("phone", "created_at", "expires_at", "attempts", "used", "ip")
    search_fields = ("phone",)
    exclude = ("code_hash",)
