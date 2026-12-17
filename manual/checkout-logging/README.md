<div dir="rtl" align="right">

# Checkout Logging — فصل ۸

نسخه‌ی جداگانه‌ی همان اپلیکیشن Checkout از فصل Metrics، با پورت 8080 و یک فایل لاگ مشترک با Filebeat. این جداسازی برای آموزش و جلوگیری از قاطی شدن داده‌های دو فصل است.

## راه‌اندازی

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/checkout-logging
mkdir -p ../observability-logs
sudo docker compose config --quiet
sudo docker compose up -d --build
curl -i http://127.0.0.1:8080/health
```

</div>

<div dir="rtl" align="right">

دایرکتوری `../observability-logs` به `/logs` داخل کانتینر وصل است. `app.py` هر رویداد را هم در stdout و هم در `/logs/demo.ndjson` می‌نویسد. فایل NDJSON یعنی هر سطر یک JSON مستقل و قابل parse. Logها مصنوعی‌اند.

</div>

<div dir="ltr" align="left">

```bash
curl -i http://127.0.0.1:8080/checkout
curl -i http://127.0.0.1:8080/checkout/fail
curl -i http://127.0.0.1:8080/checkout/slow
sudo docker compose logs --tail=50
sudo ls -l ../observability-logs
sudo tail -n 10 ../observability-logs/demo.ndjson
```

</div>

<div dir="rtl" align="right">

نکات مهم فیلدهای Log:
- `event_time`: زمان رویداد با timezone UTC؛ Filebeat آن را به @timestamp تبدیل می‌کند.
- `log.level`: info، warn، error.
- `service.name`: checkout-demo.
- `event.action`: request_received، payment_timeout یا request_completed.
- `http.request.id`: شناسه‌ی ارتباط چند رویداد یک درخواست؛ با Trace ID فرق دارد.
- `http.response.status_code`: 200، 503 در نمونه‌ها.
- `message`: توضیح خوانا برای انسان.

## تمرین

خروجی header درخواست fail را بخوانید؛ وضعیت 503 مورد انتظار و `X-Request-ID` را کپی کنید. بعد از شروع Filebeat، با همان Request ID در Kibana Discover جست‌وجو کنید.

</div>

<div dir="ltr" align="left">

```bash
for i in {1..10}; do curl -fsS http://127.0.0.1:8080/checkout >/dev/null; done
curl -i http://127.0.0.1:8080/checkout/fail
```

</div>

<div dir="rtl" align="right">

اگر لاگ چاپ می‌شود اما فایل ندارید، Bind mount، مسیر `LOG_DIR` و دسترسی فایل بررسی شود. توقف کانتینر موجب حذف فایل‌ها نمی‌شود. برنامه‌ی آموزشی log rotation انجام نمی‌دهد؛ در کار طولانی رشد فایل را بررسی کنید. فایل runtime را وارد Git نکنید.

مرحله بعدی: [Filebeat](../filebeat/).

## دسترسی از لپ‌تاپ

روی شبکه خصوصی ایزوله، آدرس `http://VM_IP:8080/health` قابل استفاده است؛ داخل VM دستورات curl همچنان با loopback اجرا می‌شوند. [راهنمای شبکه](../README.md).

</div>
