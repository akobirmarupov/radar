from rest_framework import viewsets
from rest_framework.decorators import action
from rest_framework.response import Response

from .models import Place, PlaceEvent
from .serializers import PlaceEventSerializer, PlaceSerializer


class PlaceViewSet(viewsets.ModelViewSet):
    serializer_class = PlaceSerializer
    pagination_class = None

    def get_queryset(self):
        return Place.objects.filter(owner=self.request.user).prefetch_related("alerts__user")

    def perform_create(self, serializer):
        serializer.save(owner=self.request.user)

    @action(detail=True, methods=["get"])
    def events(self, request, pk=None):
        place = self.get_object()
        qs = PlaceEvent.objects.filter(place=place).select_related("user")[:100]
        return Response(PlaceEventSerializer(qs, many=True, context={"request": request}).data)
