import math

from django.conf import settings
from django.contrib.gis.geos import Point

EARTH_RADIUS_M = 6_371_000


def make_point(lat: float, lng: float) -> Point:
    return Point(float(lng), float(lat), srid=4326)


def haversine_m(lat1, lng1, lat2, lng2) -> float:
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * EARTH_RADIUS_M * math.asin(math.sqrt(a))


def blur(lat: float, lng: float) -> tuple[float, float]:
    """Aniq joy o'rniga taxminiy joy (~500 m to'r markazi)."""
    g = settings.BLUR_GRID_DEG
    return (math.floor(lat / g) * g + g / 2, math.floor(lng / g) * g + g / 2)
