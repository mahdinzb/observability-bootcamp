<div dir="rtl" align="right">

# Uptime Kuma — پایان فصل ۵

Kuma با درخواست HTTP دوره‌ای از بیرونِ سرویس بررسی می‌کند Endpoint در دسترس است یا نه. Prometheus عمدتاً داده متریک را scrape می‌کند؛ Kuma در کنار آن برای availability ساده و نمایش تاریخچه downtime مفید است.

## اجرا

ابتدا [Checkout Metrics](../checkout-metrics/) را بالا بیاورید.

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/uptime-kuma
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:3001/ >/dev/null
```

</div>

<div dir="rtl" align="right">

- ایمیج `louislam/uptime-kuma:2` (tag شاخه ۲ متحرک است؛ نسخه دقیق آزمایش‌شده را برای تکرار ضبط ثبت کنید).
- `network_mode: host`: دسترسی به Checkout روی loopback میزبان، بدون تغییر انتشار پورت برنامه.
- `UPTIME_KUMA_HOST=0.0.0.0`: وب UI روی همه رابط‌های IPv4 VM و پورت استاندارد 3001.
- Volume `kuma_data` تنظیمات، حساب‌ها، Monitor و تاریخچه را نگه می‌دارد.

از لپ‌تاپ در شبکه خصوصی به `http://VM_IP:3001` متصل شوید و اولین حساب Admin را با رمز غیرتکراری بسازید.

## ساخت دو Monitor

1. Add New Monitor.
2. نوع `HTTP(s)`.
3. نام Checkout Health و URL زیر؛ interval مثلاً 30 ثانیه.
4. Save و وضعیت موفق را ببینید.
5. Monitor دوم با نام Checkout Request بسازید.

| نام | URL از دید Kuma |
| --- | --- |
| Checkout Health | http://127.0.0.1:8082/health |
| Checkout Request | http://127.0.0.1:8082/checkout |

در یک کانتینر bridge معمولی، 127.0.0.1 همان کانتینر می‌بود؛ اینجا چون حالت host است، loopback VM قابل دسترسی است. هر دو endpoint از برنامه‌ی یکسان هستند اما مسیرهای متفاوت را می‌سنجند.

## تمرین قطع و بازیابی

</div>

<div dir="ltr" align="left">

```bash
cd ../checkout-metrics
sudo docker compose stop checkout-demo
# حداقل یک یا چند دوره چک، مطابق retry تنظیم‌شده صبر کنید.
sudo docker compose start checkout-demo
```

</div>

<div dir="rtl" align="right">

در UI وضعیت DOWN و سپس UP و تاریخچه Incident را بررسی کنید. برای نشان دادن API error، می‌توان یک Monitor موقت روی `/checkout/fail` ساخت؛ انتظار پاسخ 503 است. پس از تمرین Monitor نمونه را غیرفعال کنید. از routeهای مصنوعی برای تمرین استفاده کنید.

## عیب‌یابی

- Kuma UI باز نیست: Logs و پورت 3001، دسترسی شبکه و listener را بررسی کنید.
- UI باز است ولی Monitor DOWN: از VM همان URL را curl کنید؛ نام URL و HTTP status، timeout و بازه retry را بررسی کنید.
- تست سلامت UI به‌تنهایی به معنی موفق بودن monitor یا ارسال notification نیست.
- برای ارسال اعلان واقعی، Notification provider را دستی تنظیم و تست کنید. Secret را در Git ذخیره نکنید.

مستندات: [Uptime Kuma](https://github.com/louislam/uptime-kuma) · [Environment variables](https://github.com/louislam/uptime-kuma/wiki/Environment-Variables)

> توجه: `VM_IP` را با IPv4 خصوصی VM جایگزین کنید. فقط در شبکه lab ایزوله اجرا کنید؛ [راهنمای دسترسی و حالت loopback](../README.md).

</div>
