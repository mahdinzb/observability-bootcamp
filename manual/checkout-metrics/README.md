<div dir="rtl" align="right">

# Checkout Metrics — فصل‌های ۵، ۶ و ۷

این اپلیکیشن Python کوچک، یک درخواست پرداخت فروشگاه را شبیه‌سازی می‌کند؛ بدون دیتابیس و وابستگی خارجی Python. امکان ساخت ترافیک موفق، کند، خطا و صف وجود دارد. کد `app.py`، Dockerfile و Compose جزو ریپو هستند.

## اجرا

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/checkout-metrics
sudo docker compose config --quiet
sudo docker compose up -d --build
sudo docker compose ps
curl -i http://127.0.0.1:8082/health
```

</div>

<div dir="rtl" align="right">

پورت VM برابر 8082 است و به 8080 داخل کانتینر map شده. نام سرویس Compose برابر `checkout-demo` و نام کانتینر `checkout-metrics` است. لاگ‌های این instance در `./logs/demo.ndjson` قرار می‌گیرند و جدا از فصل Logging هستند. مسیرها نسبی‌اند. اگر Docker پوشه logs را ساخت، دسترسی فایل را متناسب با user میزبان بررسی کنید.

## API و خروجی مورد انتظار

| مسیر | پاسخ هدف | کاربرد |
| --- | --- | --- |
| /health | 200 | Health Check (در متریک‌های Checkout شمرده نمی‌شود) |
| /checkout | 200 حدود 0.05s | درخواست موفق |
| /checkout/slow | 200 حدود 2s به‌علاوه انتظار صف | Latency |
| /checkout/fail | 503 | خطای مصنوعی پرداخت |
| /metrics | 200 متن Prometheus | جمع‌آوری متریک |

</div>

<div dir="ltr" align="left">

```bash
curl -i http://127.0.0.1:8082/checkout
curl -i http://127.0.0.1:8082/checkout/fail
curl -i http://127.0.0.1:8082/checkout/slow
curl -fsS http://127.0.0.1:8082/metrics
```

</div>

<div dir="rtl" align="right">

چهار Worker slot داریم؛ بیشتر از چهار درخواست هم‌زمان وارد صف می‌شوند. مدت‌های بالا تاخیر مصنوعی هستند، نه SLA واقعی. ID درخواست در header `X-Request-ID` وجود دارد اما عمداً Label متریک نیست.

## ساخت داده برای Golden Signals

</div>

<div dir="ltr" align="left">

```bash
for i in {1..15}; do
  curl -fsS http://127.0.0.1:8082/checkout >/dev/null
  curl -sS -o /dev/null http://127.0.0.1:8082/checkout/fail
  sleep 1
done
# تنها در VM lab؛ حدود ۴۰ ثانیه بار کنترل‌شده
seq 1 80 | xargs -P 8 -I{} curl -fsS --max-time 20 -o /dev/null http://127.0.0.1:8082/checkout/slow
```

</div>

<div dir="rtl" align="right">

| Golden Signal | متریک / Query |
| --- | --- |
| Traffic | `sum(rate(checkout_requests_total[5m]))` |
| Errors | `sum(rate(checkout_requests_total{status=~"5.."}[5m]))` |
| Latency | `histogram_quantile(0.95,sum by(le)(rate(checkout_request_duration_seconds_bucket[5m])))` |
| Saturation | `100 * checkout_workers_busy / checkout_worker_capacity` و `checkout_queue_waiting` |

برای خطا درصد از تقسیم نرخ 5xx بر نرخ کل استفاده کنید. اگر نرخ کل صفر است درصد معنی ندارد؛ شرط حداقل تقاضا را فراموش نکنید. Query کامل در [Grafana](../grafana/).

متریک‌ها در RAM برنامه‌اند و پس از restart reset می‌شوند؛ Prometheus تاریخچه scrape قبلی را دارد. `/health` موفق تضمین نمی‌کند مسیر Checkout هم موفق است. این نکته را در Kuma و Incident بررسی کنید.

## خطاهای رایج

- اگر `up{job="checkout"}` صفر است، readiness و آدرس 8082 را با curl بررسی کنید.
- اگر نمودار flat است، ترافیک تولید کنید و بازه طولانی‌تر بگیرید؛ scrape هر 15s است.
- بررسی لاگ: `sudo docker compose logs --tail=80` یا `sudo tail -n 10 logs/demo.ndjson`.
- برای توقف از `sudo docker compose stop` استفاده کنید.

## دسترسی از لپ‌تاپ

روی شبکه خصوصی ایزوله، آدرس `http://VM_IP:8082/health` قابل استفاده است؛ داخل VM دستورات curl همچنان با loopback اجرا می‌شوند. [راهنمای شبکه](../README.md).

</div>
