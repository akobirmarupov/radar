from django.db.models import Q

from apps.accounts.models import User
from apps.friends.models import Friendship


def sos_recipients(user):
    """SOS barcha qabul qilingan do'stlarga yuboriladi.

    Circle a'zolari ham do'st bo'lishi shart (circle'ga faqat do'st qo'shiladi), shuning uchun
    ular ham shu ro'yxatga kiradi. Favqulodda holatda ulashish to'xtatilgan bo'lsa ham yuboriladi.
    """
    ids = set()
    rows = (
        Friendship.objects.filter(status=Friendship.ACCEPTED)
        .filter(Q(from_user=user) | Q(to_user=user))
        .values_list("from_user_id", "to_user_id")
    )
    for a, b in rows:
        ids.add(b if a == user.id else a)
    return list(User.objects.filter(id__in=ids, is_active=True))
