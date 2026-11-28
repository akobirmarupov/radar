from django.urls import path

from .views import AppConfigView, WhoSeesMeView

urlpatterns = [
    path("app/config/", AppConfigView.as_view(), name="app-config"),
    path("me/viewers/", WhoSeesMeView.as_view(), name="me-viewers"),
]
