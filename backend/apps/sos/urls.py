from django.urls import path

from .views import SafeArrivalView, SOSResolveView, SOSView

urlpatterns = [
    path("sos/", SOSView.as_view(), name="sos"),
    path("sos/<int:pk>/resolve/", SOSResolveView.as_view(), name="sos-resolve"),
    path("safe/", SafeArrivalView.as_view(), name="safe-arrival"),
]
