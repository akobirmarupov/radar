"""Ruxsat mantig'i: kim kimning joylashuvini ko'ra oladi (TZ 9: IDOR'dan himoya).

Qoida: joylashuvni faqat qabul qilingan (accepted) do'stlik orqali, egasi shu do'stga
ulashishni yoqqan bo'lsa va egasi ulashishni umuman to'xtatmagan bo'lsa ko'rish mumkin.
"""

from django.contrib.auth import get_user_model
from django.db.models import Q

from .models import Friendship


def viewers_of(user):
    """user'ning joylashuvini ko'ra oladigan foydalanuvchilar."""
    if not user.is_sharing_active():
        return []
    User = get_user_model()
    ids = set()
    rows = (
        Friendship.objects.filter(status=Friendship.ACCEPTED)
        .filter(Q(from_user=user, share_from_to=True) | Q(to_user=user, share_to_from=True))
        .values_list("from_user_id", "to_user_id")
    )
    for a, b in rows:
        ids.add(b if a == user.id else a)
    return list(User.objects.filter(id__in=ids, is_active=True))


def viewer_ids_of(user) -> list:
    return [u.id for u in viewers_of(user)]


def viewable_users(viewer):
    """viewer ko'ra oladigan foydalanuvchilar (o'zi bundan mustasno)."""
    User = get_user_model()
    ids = set()
    rows = (
        Friendship.objects.filter(status=Friendship.ACCEPTED)
        .filter(Q(to_user=viewer, share_from_to=True) | Q(from_user=viewer, share_to_from=True))
        .values_list("from_user_id", "to_user_id")
    )
    for a, b in rows:
        ids.add(b if a == viewer.id else a)
    return [u for u in User.objects.filter(id__in=ids, is_active=True) if u.is_sharing_active()]


def can_view(viewer, target) -> bool:
    if viewer.id == target.id:
        return True
    if not target.is_sharing_active():
        return False
    f = Friendship.between(viewer, target)
    return bool(f and f.status == Friendship.ACCEPTED and f.shares(target))


def are_friends(a, b) -> bool:
    f = Friendship.between(a, b)
    return bool(f and f.status == Friendship.ACCEPTED)
