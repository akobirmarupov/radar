from django.contrib import admin

from .models import Circle, CircleMember, Friendship, Invite, Report


@admin.register(Friendship)
class FriendshipAdmin(admin.ModelAdmin):
    list_display = ("from_user", "to_user", "status", "share_from_to", "share_to_from", "created_at")
    list_filter = ("status",)
    search_fields = ("from_user__phone", "to_user__phone")
    raw_id_fields = ("from_user", "to_user", "blocked_by")


@admin.register(Invite)
class InviteAdmin(admin.ModelAdmin):
    list_display = ("code", "inviter", "phone", "expires_at", "used_by")
    raw_id_fields = ("inviter", "used_by")


class CircleMemberInline(admin.TabularInline):
    model = CircleMember
    extra = 0
    raw_id_fields = ("user",)


@admin.register(Circle)
class CircleAdmin(admin.ModelAdmin):
    list_display = ("name", "owner", "created_at")
    inlines = [CircleMemberInline]
    raw_id_fields = ("owner",)


@admin.register(Report)
class ReportAdmin(admin.ModelAdmin):
    list_display = ("created_at", "reporter", "reported_user", "resolved")
    list_filter = ("resolved",)
    raw_id_fields = ("reporter", "reported_user")
    actions = ["mark_resolved", "block_reported"]

    @admin.action(description="Hal qilindi deb belgilash")
    def mark_resolved(self, request, queryset):
        queryset.update(resolved=True)

    @admin.action(description="Shikoyat qilingan foydalanuvchini bloklash")
    def block_reported(self, request, queryset):
        from apps.accounts.models import User

        User.objects.filter(id__in=queryset.values("reported_user")).update(is_active=False)
        queryset.update(resolved=True)
