import uuid

from django.conf import settings
from django.db import models


class CapturedMessage(models.Model):
    """Bolaning telefonidagi ilxabar ilovasi (Telegram va boshqalar) bildirishnomasidan
    olingan bitta xabar: kim yozgani (sender) va matni (text).

    Qurilma (bola telefoni) Android bildirishnoma o'qish (NotificationListener) orqali ushlaydi
    va bu yerga yuboradi. Faqat ACTIVE GuardianLink'ga ega ota-ona ko'ra oladi.
    """

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    child = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="captured_messages",
        help_text="Qaysi (nazoratdagi) foydalanuvchining telefonida ushlangani",
    )
    source_app = models.CharField(max_length=40, db_index=True, help_text="telegram, whatsapp, instagram ...")
    sender = models.CharField(max_length=200, blank=True, help_text="Jo'natuvchi ismi, masalan 'Sardor'")
    text = models.TextField(blank=True, help_text="Xabar matni (bildirishnomada ko'ringan qismi)")
    posted_at = models.DateTimeField(db_index=True, help_text="Bildirishnoma kelgan vaqt")
    dedup_key = models.CharField(
        max_length=80, blank=True, db_index=True, help_text="Qurilma hisoblagan takrorlanmaslik kaliti"
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-posted_at"]

    def __str__(self):
        return f"{self.source_app}:{self.sender}"
