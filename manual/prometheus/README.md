<div dir="rtl" align="right">

# Prometheus — فصل ۵

Prometheus متریک‌ها را با Pull دوره‌ای جمع می‌کند، با Timestamp و Label ذخیره می‌کند و با PromQL در اختیارتان می‌گذارد.

## فایل‌ها

- `compose.yaml`: ایمیج `prom/prometheus:v3.13.7`، پورت 9090، retention هفت روز.
- `prometheus.initial.yml`: فقط self-scrape برای شروع آموزش.
- `prometheus.yml`: کانفیگ کامل با سه Job یعنی `prometheus`، `node` و `checkout`.

`network_mode: host` برای دسترسی ساده به Node Exporter و Checkout روی loopback میزبان است. در این حالت بخش `ports` لازم نیست؛ خود Prometheus روی `0.0.0.0:9090` گوش می‌دهد تا هم loopback و هم شبکه خصوصی VM قابل استفاده باشد. کانفیگ به‌صورت read-only mount می‌شود و Volume `prometheus_data` تاریخچه را نگه می‌دارد.

## راه‌اندازی

از پوشه همین ابزار:

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/prometheus
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:9090/-/ready
sudo docker compose exec -T prometheus promtool check config /etc/prometheus/prometheus.yml
```

</div>

<div dir="rtl" align="right">

برای اجرای مرحله‌ای از self-scrape، قبل از اولین start نسخه کامل را پشتیبان بگیرید. اگر فایل را قبلاً تغییر داده‌اید، از اسم پشتیبان جدید استفاده کنید:

</div>

<div dir="ltr" align="left">

```bash
cp -n prometheus.yml prometheus.full.yml.bak
cp prometheus.initial.yml prometheus.yml
sudo docker compose up -d
```

</div>

<div dir="rtl" align="right">

پس از بالا آمدن [Node Exporter](../node-exporter/) و [Checkout Metrics](../checkout-metrics/) jobهای زیر را به همان فهرست `scrape_configs` اضافه کنید (یا نسخه کامل پشتیبان را بعد از مقایسه برگردانید):

</div>

<div dir="ltr" align="left">

```yaml
  - job_name: node
    static_configs:
      - targets: ["127.0.0.1:9100"]
  - job_name: checkout
    static_configs:
      - targets: ["127.0.0.1:8082"]
```

</div>

<div dir="rtl" align="right">

`scrape_interval: 15s` به معنی فاصله جمع‌آوری نمونه‌ها است؛ `job_name` نام گروه هدف و `static_configs` لیست مقصدها است. مسیر scrape پیش‌فرض `/metrics` است. مراقب indent در YAML باشید.

</div>

<div dir="ltr" align="left">

```bash
sudo docker compose run --rm --no-deps --entrypoint promtool prometheus check config /etc/prometheus/prometheus.yml
sudo docker compose up -d --force-recreate prometheus
```

</div>

<div dir="rtl" align="right">

بازسازی کنترل‌شده باعث می‌شود حتی اگر ادیتور فایل را با inode جدید ذخیره کرده باشد کانتینر فایل جدید را ببیند؛ Volume تاریخچه حفظ می‌شود. در Production روش reload را مطابق معماری خود انتخاب کنید.

## تست در UI

از لپ‌تاپ در شبکه خصوصی وارد `http://VM_IP:9090` شوید و در Targets وضعیت هدف‌ها را بررسی کنید. Jobهایی که هنوز ابزارشان اجرا نشده DOWN هستند. با اجرای هر target و گذشت یک یا چند scrape، باید UP شود.

</div>

<div dir="ltr" align="left">

```promql
up
up{job="node"}
node_memory_MemAvailable_bytes
rate(node_cpu_seconds_total{mode="idle"}[5m])
```

</div>

<div dir="rtl" align="right">

## تمرین مقدماتی PromQL

| هدف | Query |
| --- | --- |
| مصرف CPU (درصد، به تفکیک instance) | `100 * (1 - avg by(instance)(rate(node_cpu_seconds_total{mode="idle"}[5m])))` |
| مصرف RAM (درصد) | `100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)` |
| تعداد درخواست در ثانیه | `sum(rate(checkout_requests_total[5m]))` |
| تعداد خطا در پنج دقیقه (تقریبی) | `sum(increase(checkout_requests_total{status=~"5.."}[5m]))` |
| p95 زمان پاسخ (ثانیه) | `histogram_quantile(0.95,sum by(le)(rate(checkout_request_duration_seconds_bucket[5m])))` |
| تعداد نشست‌های کاری اشغال | `checkout_workers_busy` |
| صف انتظار | `checkout_queue_waiting` |

ابتدا ترافیک بسازید و دست‌کم چند scrape منتظر بمانید. Counter معمولاً افزایش می‌یابد (با restart می‌تواند reset شود)، Gauge بالا و پایین می‌رود، Histogram توزیع مشاهدات را در bucketها نگه می‌دارد. `rate` نرخ بر ثانیه است و `increase` افزایش تخمینی در بازه. p95 تخمینی محاسبه‌شده از bucketهاست، نه بیشینه. از Labelهای دارای مقدار نامحدود مانند Request ID در Metric خودداری کنید؛ cardinality بالا هزینه CPU/RAM و Storage ایجاد می‌کند.

## عیب‌یابی و نگهداری

- Targets DOWN: با curl از میزبان همان آدرس target را بررسی کنید؛ `up=0` یعنی scrape ناموفق نه الزاماً خاموش بودن کل سیستم.
- داده خالی: نام metric، label، بازه زمانی و مقدار `up` را بررسی کنید. نبود داده با صفر یکی نیست.
- اگر با تغییر YAML خطای start دارید، `promtool` و Logs را بررسی کنید.
- `--storage.tsdb.retention.time=7d` نگهداری زمانی را تنظیم می‌کند؛ برای Production اندازه دیسک و retention جداگانه محاسبه شوند.
- `sudo docker compose stop` سرویس را متوقف می‌کند؛ تاریخچه در Volume می‌ماند.

مستندات: [Installation](https://prometheus.io/docs/prometheus/latest/installation/) · [Configuration](https://prometheus.io/docs/prometheus/latest/configuration/configuration/) · [PromQL functions](https://prometheus.io/docs/prometheus/latest/querying/functions/)

> توجه: `VM_IP` را با IPv4 خصوصی VM جایگزین کنید. فقط در شبکه lab ایزوله اجرا کنید؛ [راهنمای دسترسی و حالت loopback](../README.md).

</div>
