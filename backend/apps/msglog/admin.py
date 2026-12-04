from django.contrib import admin

from .models import CapturedMessage


@admin.register(CapturedMessage)
class CapturedMessageAdmin(admin.ModelAdmin):
    list_display = ("child", "source_app", "sender", "short_text", "posted_at", "created_at")
    list_filter = ("source_app",)
    search_fields = ("sender", "text")
    readonly_fields = ("id", "created_at")
    date_hierarchy = "posted_at"

    @admin.display(description="Matn")
    def short_text(self, obj):
        return (obj.text or "")[:60]
