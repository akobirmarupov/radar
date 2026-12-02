from django.urls import path

from .views import (
    AlertHandledView,
    AlertListCreateView,
    LinkDetailView,
    LinkListView,
    PairingCodeView,
    PairingPreviewView,
    RedeemView,
    SupervisionView,
)

urlpatterns = [
    path("guardian/pairing-code/", PairingCodeView.as_view(), name="guardian-pairing-code"),
    path("guardian/pairing-code/<str:code>/preview/", PairingPreviewView.as_view(), name="guardian-pair-preview"),
    path("guardian/pair/", RedeemView.as_view(), name="guardian-pair"),
    path("guardian/links/", LinkListView.as_view(), name="guardian-links"),
    path("guardian/links/<uuid:link_id>/", LinkDetailView.as_view(), name="guardian-link-detail"),
    path("guardian/supervision/", SupervisionView.as_view(), name="guardian-supervision"),
    path("guardian/alerts/", AlertListCreateView.as_view(), name="guardian-alerts"),
    path("guardian/alerts/<uuid:alert_id>/handled/", AlertHandledView.as_view(), name="guardian-alert-handled"),
]
