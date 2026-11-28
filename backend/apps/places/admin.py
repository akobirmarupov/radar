from django.contrib.gis import admin

from .models import Place, PlaceAlert, PlaceEvent


class PlaceAlertInline(admin.TabularInline):
    model = PlaceAlert
    extra = 0
    raw_id_fields = ("user",)


@admin.register(Place)
class PlaceAdmin(admin.GISModelAdmin):
    list_display = ("name", "owner", "radius_m", "created_at")
    raw_id_fields = ("owner", "circle")
    inlines = [PlaceAlertInline]


@admin.register(PlaceEvent)
class PlaceEventAdmin(admin.ModelAdmin):
    list_display = ("occurred_at", "place", "user", "type")
    list_filter = ("type",)
    raw_id_fields = ("place", "user")
