<div dir="rtl" align="right">

# Incident Management — فصل ۱۰

تمرین جمع‌بندی: یک فروشگاه آزمایشی داریم که در حالت normal سالم است ولی برخی سفارش‌ها خطا می‌دهند یا کند می‌شوند. هدف، پیدا کردن نشانه‌ها، محدود کردن دامنه مشکل، اقدام کنترل‌شده و ارائه گزارش مستند است؛ نه حفظ کردن ابزار.

## سناریو ۱: UI سلامت است اما خرید خطا دارد

از VM lab و با Checkout Metrics آماده:

</div>

<div dir="ltr" align="left">

```bash
curl -i http://127.0.0.1:8082/health
curl -i http://127.0.0.1:8082/checkout
curl -i http://127.0.0.1:8082/checkout/fail
```

</div>

<div dir="rtl" align="right">

- تفاوت availability endpoint و رفتار مسیر واقعی.
- در Grafana نرخ درخواست و Error rate را ببینید؛ از زمان مشاهده و بازه واقعی یادداشت بردارید.
- اگر CPU/RAM سالم است، نتیجه نگیرید که سرویس سالم است. خطا می‌تواند از منطق برنامه یا وابستگی باشد.
- در Checkout Logging یک بار همان سناریو روی پورت 8080 را بسازید و با request ID در Kibana جست‌وجو کنید. این دو instance جدا هستند؛ ID نمونه اول را در Filebeat انتظار نداشته باشید.

## سناریو ۲: کندی سرویس وابسته

</div>

<div dir="ltr" align="left">

```bash
curl -i http://127.0.0.1:8081/order/slow
curl -i http://127.0.0.1:8081/order/fail
```

</div>

<div dir="rtl" align="right">

در APM با trace ID مسیر Order → Payment را پیدا کنید. وضعیت HTTP، زمان transaction/span، log مرتبط و خطای dependency را کنار هم قرار دهید. فرق symptom (کندی Order) و cause (در این مثال تأخیر مصنوعی Payment) را توضیح دهید.

## سناریو ۳: قطع وابستگی قابل بازیابی

فقط روی همین محیط lab و با Checkout Metrics فعال، از پوشه checkout-metrics:

</div>

<div dir="ltr" align="left">

```bash
sudo docker compose stop checkout-demo
# Kuma Down و Prometheus up=0 را پس از زمان check/scrape مشاهده کنید.
sudo docker compose start checkout-demo
curl -i http://127.0.0.1:8082/health
```

</div>

<div dir="rtl" align="right">

بعد از بازیابی، وضعیت target/monitor، درخواست واقعی و نمودارها را دوباره بررسی کنید. اگر alert resolved نیست، Evaluation interval، پنجره Query و pending/keep-firing را بررسی کنید.

## Runbook ساده

| بخش | سؤال |
| --- | --- |
| Alert / impact | چه علامتی دیده‌ایم و چه کسی/چه چیزی تحت تأثیر است؟ |
| اولین بررسی | آیا مشکل قابل تکرار است؟ Metrics/Logs/Traces چه می‌گویند؟ |
| اقدام محدود | چه اقدام ساده و قابل برگشت داریم؟ مجوز و ریسک آن چیست؟ |
| Verification | بعد از اقدام چه شاهدی بازگشت سرویس را نشان می‌دهد؟ |
| Escalation | اگر حل نشد، چه شواهدی را با همکار ارشد/مالک سرویس به اشتراک می‌گذاریم؟ |

Junior لازم نیست همه مشکل‌ها را خودش حل کند. محدودیت دسترسی، آزمایش‌های انجام‌شده، خطاهای مشاهده‌شده و فرضیه را شفاف ثبت کند.

## قالب Postmortem بدون سرزنش

</div>

<div dir="ltr" align="left">

```markdown
# Incident: [عنوان]
- تاریخ/بازه و محیط:
- تأثیر قابل مشاهده (تعداد درخواست/زمان در صورت موجود بودن):
- خلاصه:
- Timeline (UTC یا timezone مشخص):
- شواهد Metrics / Logs / Traces:
- علت ریشه‌ای یا فرضیه و موارد نامطمئن:
- اقدام فوری و روش تایید بازیابی:
- چه چیز خوب پیش رفت / چه چیزی بهتر شود:
- Action items: کار، مالک، تاریخ پیگیری:
```

</div>

<div dir="rtl" align="right">

در مورد مسئله واقعی، از فرضیه‌های بدون شاهد و مقصر دانستن افراد پرهیز کنید. برای AI فقط داده مصنوعی یا پاک‌سازی‌شده ارسال کنید؛ خروجی پیشنهادی را با مستندات رسمی بررسی و ابتدا در lab تست کنید.

</div>
