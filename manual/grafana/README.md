<div dir="rtl" align="right">

# Grafana — فصل ۶ و ۷

Grafana برای خواندن داده از Data Source، Query، Visualization، Dashboard و Alerting استفاده می‌شود. در این دوره Prometheus محل ذخیره متریک است؛ Grafana رابط دیدن و تحلیل آن.

## اجرا و Data Source (فصل ۶)

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/grafana
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
curl -fsS http://127.0.0.1:3000/api/health
```

</div>

<div dir="rtl" align="right">

ایمیج `grafana/grafana:13.4.0-ubuntu` است. حالت host استفاده شده و `GF_SERVER_HTTP_ADDR` روی `0.0.0.0` تنظیم شده است. Volume `grafana_data` داشبوردها، Data Source و Ruleها را نگه می‌دارد.

از لپ‌تاپ در شبکه خصوصی وارد `http://VM_IP:3000` شوید. ورود اولیه در نصب تازه admin/admin است؛ بلافاصله رمز را تغییر دهید. اگر از Volume قبلی استفاده می‌کنید، رمز قبلی برقرار است.

1. از Connections → Data sources، Add data source و Prometheus را انتخاب کنید.
2. URL برابر `http://127.0.0.1:9090` باشد؛ از دید فرایند Grafana حالت host است، پس به Prometheus VM دسترسی دارد.
3. Scrape interval برابر 15s مطابق Prometheus. Save & test.
4. در Explore کوئری `up` را اجرا کنید. برای هر target فعال باید 1 باشد.
5. برای Dashboard شامل CPU/RAM/Disk می‌توانید در Dashboards → New → Import از Dashboard عمومی Node Exporter Full (ID 1860، در صورت دسترسی) استفاده کنید؛ datasource و job/instance را انتخاب کنید. اگر Dashboard خارجی در دسترس نبود خودتان panelها را بسازید.

### Dashboard اپلیکیشن / Four Golden Signals

از Dashboards → New dashboard → Add visualization؛ Prometheus را انتخاب و هر panel را با Query زیر بسازید. ابتدا [Checkout Metrics](../checkout-metrics/) را اجرا و ترافیک تولید کنید.

| عنوان Panel | Query | واحد |
| --- | --- | --- |
| Requests per second | `sum(rate(checkout_requests_total[$__rate_interval]))` | req/s |
| Errors per second | `sum(rate(checkout_requests_total{status=~"5.."}[$__rate_interval]))` | req/s |
| Error percentage | `100 * sum(rate(checkout_requests_total{status=~"5.."}[$__rate_interval])) / sum(rate(checkout_requests_total[$__rate_interval]))` | Percent (0–100) |
| p95 Latency | `histogram_quantile(0.95,sum by(le)(rate(checkout_request_duration_seconds_bucket[$__rate_interval])))` | seconds |
| Worker Saturation | `100 * checkout_workers_busy / checkout_worker_capacity` | Percent (0–100) |
| Queue | `checkout_queue_waiting` | count |

اگر درخواست نداریم، Error percentage ممکن است NaN یا No data باشد؛ داده صفرسازی بی‌دلیل نکنید. Dashboard را روی Last 15 minutes، Refresh حدود 15s–30s تنظیم کنید. `$__rate_interval` برای dashboard بر اساس scrape interval و interval نمایش انتخاب می‌شود؛ در Alert باید پنجره ثابت مانند `[5m]` بگذارید.

برای Dashboard زیرساخت، Queryهای CPU/RAM در [Prometheus](../prometheus/) آمده‌اند؛ Panel نوع Time series یا Gauge، Unit، Legend و threshold را درست تنظیم کنید. برای متغیر instance، در Dashboard settings → Variables یک Query variable از Prometheus بسازید، مثلاً `label_values(up{job="node"}, instance)` و در Queryها از `instance=~"$instance"` استفاده کنید.

## فصل ۷ — Alerting و Email

### ۱. SMTP (اختیاری)

فقط وقتی قصد ارسال ایمیل واقعی دارید، فایل example را کپی کرده و تنظیمات provider خود را وارد کنید. `compose.smtp.yaml` با فایل اصلی merge می‌شود:

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/grafana
# اگر فایل موجود است، آن را overwrite نکنید.
[ -e .env.smtp ] || sudo install -m 600 .env.smtp.example .env.smtp
sudo nano .env.smtp
sudo docker compose -f compose.yaml -f compose.smtp.yaml config --quiet
sudo docker compose -f compose.yaml -f compose.smtp.yaml up -d
```

</div>

<div dir="rtl" align="right">

مقادیر `GF_SMTP_HOST`، User، Password، From address، TLS policy را مطابق ارائه‌دهنده قرار دهید. مقدار نمونه واقعی نیست؛ از App password/secret معتبر provider استفاده کنید. در UI به Alerting → Contact points بروید، Email اضافه و Test ارسال کنید. رمز در Git ذخیره نشود. فایل `.env.smtp` در gitignore است. مقادیر env ممکن است برای admin Docker از طریق inspect دیده شوند؛ این روش ساده فقط مخصوص محیط خصوصی است.

بعد از فعال کردن Overlay، برای دستورات up/recreate هم از هر دو فایل استفاده کنید؛ اجرای دوباره `docker compose up -d` با فقط Compose اصلی ممکن است تنظیمات SMTP را حذف کند.

### ۲. ساخت Rule ساده CPU

در Alerting → Alert rules → New alert rule:

- Query Prometheus: `100 * (1 - avg by(instance)(rate(node_cpu_seconds_total{mode="idle"}[5m])))`
- اگر Query range است، Reduce (مثلاً Last) و Threshold بالاتر از 80؛ یا از query/شرط ساده UI استفاده کنید.
- Evaluation interval مثلاً 30s–1m و Pending period مثلاً 2m. برای تمرین کنترل‌شده می‌توانید موقتاً threshold متناسب با مقدار فعلی را تنظیم کنید و سپس برگردانید.
- Folder و Evaluation group، Contact point یا Notification policy، Label مثل `severity=warning`.
- Summary: مصرف CPU روی instance مشخص بیش از حد است. Description: مقدار، threshold، نام میزبان، مدت و اقدام پیشنهادی بررسی شود.

### ۳. ساخت Application Alert

Query برای نرخ خطا در درصد (با شرط وجود درخواست):

</div>

<div dir="ltr" align="left">

```promql
(
  100 * sum(rate(checkout_requests_total{status=~"5.."}[5m]))
      / sum(rate(checkout_requests_total[5m]))
)
and (sum(rate(checkout_requests_total[5m])) > 0)
```

</div>

<div dir="rtl" align="right">

Threshold آموزشی مثلاً بالاتر از 20٪ و Pending برابر 1m؛ با درخواست‌های `/checkout/fail` در README اپلیکیشن خطا تولید کنید. پنجره 5m برای تمرین کوتاه به داده کافی نیاز دارد. به محض پایان تمرین Rule یا threshold را به وضعیت عادی برگردانید. Error/No data policy و اعلان‌های ناشی از آن را جداگانه تنظیم کنید؛ اگر Query خالی است، آن را الزاماً سالم یا خطا فرض نکنید.

حالت Normal → Pending → Firing/Alerting → Normal/Resolved را در UI ببینید. هشدار قابل اقدام باید مشخص کند چه چیزی خراب است، چه کسی بررسی کند و قدم بعدی چیست. Notification test موفق نشانه‌ی ارزیابی درست Rule نیست، و firing شدن Rule نیز ضامن تحویل ایمیل نیست؛ هر دو را جدا تست کنید.

## عیب‌یابی و نگهداری

- Data Source fail: curl Prometheus از VM، آدرس 9090 و health Prometheus را چک کنید.
- No data: بازه، job، instance، metric name و targets.
- Query کند: ابتدا بازه زمانی و aggregation/تعداد سری‌ها را کوچک‌تر کنید.
- SMTP fail: `sudo docker compose logs --tail=100 grafana`، TLS/Port، From address، credential و Policy را بررسی کنید؛ Secret را در خروجی عمومی نگذارید.
- `sudo docker compose stop` داده persistent را حذف نمی‌کند.

مستندات: [Grafana Docker](https://grafana.com/docs/grafana/latest/setup-grafana/installation/docker/) · [Prometheus Data Source](https://grafana.com/docs/grafana/latest/datasources/prometheus/) · [Alerting](https://grafana.com/docs/grafana/latest/alerting/) · [Email contact point](https://grafana.com/docs/grafana/latest/alerting/configure-notifications/manage-contact-points/integrations/configure-email/)

> توجه: `VM_IP` را با IPv4 خصوصی VM جایگزین کنید. فقط در شبکه lab ایزوله اجرا کنید؛ [راهنمای دسترسی و حالت loopback](../README.md).

</div>
