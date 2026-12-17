<div dir="rtl" align="right">

# Observability Bootcamp

محیط lab عملی دوره ۲۰ ساعته Observability برای کارآموزان و نیروهای Junior DevOps/SRE.

در این پروژه، یک سرویس ساده‌ی فروشگاه را مانیتور می‌کنیم، متریک‌ها را می‌خوانیم، داشبورد و هشدار می‌سازیم، لاگ‌ها را جمع‌آوری می‌کنیم و مسیر یک درخواست را بین دو سرویس دنبال می‌کنیم. تمام داده‌ها مصنوعی و ابزارها قابل اجرا با Docker Compose هستند.

## دو روش اجرا (یکی را انتخاب کنید)

| روش | مناسب برای | محل فایل‌ها |
| --- | --- | --- |
| [راه‌اندازی خودکار](setup-observability-lab.sh) | آماده‌سازی یک‌باره VM، یا مدرس | پیش‌فرض: پوشه‌های جدا در `/opt` |
| [راه‌اندازی دستی](manual/README.md) | یادگیری مرحله‌به‌مرحله، بدون اجرای اسکریپت نصب | پوشه‌های مستقل در `manual/` داخل همین ریپو |

هر دو روش از همان ایمیج‌ها، پورت‌ها، کانفیگ‌ها و اپلیکیشن‌های دوره استفاده می‌کنند. روش دستی نیازی به اجرای اسکریپت اصلی ندارد. **این دو روش را هم‌زمان روی یک VM اجرا نکنید**؛ نام کانتینرها و پورت‌ها مشترک‌اند. اگر قبلاً روش خودکار را اجرا کرده‌اید، قبل از جابه‌جایی، وضعیت کانتینرها و Volumeهای همان نصب را بررسی کنید؛ برای جلوگیری از حذف داده، نصب قبلی را خودکار پاک نمی‌کنیم.

## پیش‌نیازها

- یک VM خصوصی Ubuntu/Linux با Docker Engine اصلی Linux و Docker Compose v2 (نه Docker Desktop/Rootless).
- پیشنهاد برای شروع کل مجموعه: ۴ vCPU، حداقل حدود ۸ GB RAM و ۲۰ GB فضای خالی؛ برای اجرای هم‌زمان Elastic و سایر ابزارها ۱۲ GB RAM و فضای بیشتر راحت‌تر است. میزان واقعی مصرف به داده‌ها و مدت کار بستگی دارد.
- دسترسی SSH، Git، curl، Python 3 (برای ابزار کمکی اختیاری)، دسترسی به رجیستری ایمیج‌ها و PyPI برای ساخت اپلیکیشن APM.
- محیط شخصی و ایزوله. **برای Production نیست.** امنیت Elasticsearch در این lab غیرفعال است؛ پورت‌های منتشرشده روی همه رابط‌های IPv4 ماشین (`0.0.0.0`) گوش می‌دهند تا از شبکه خصوصی قابل دسترسی باشند. فقط در شبکه ایزوله و مورد اعتماد اجرا کنید؛ پورت‌ها را به اینترنت یا شبکه غیرقابل اعتماد باز نکنید. Node Exporter نیز برای دیدن وضعیت host به فایل‌سیستم و PID namespace میزبان دسترسی خواندنی دارد.

راهنمای نصب رسمی Docker: [Docker Engine on Ubuntu](https://docs.docker.com/engine/install/ubuntu/). اگر Docker از قبل نصب است آن را حذف/نصب مجدد نکنید.

## مسیر یادگیری

| فصل | موضوع | راهنمای عملی |
| --- | --- | --- |
| ۱–۴ | Monitoring / Observability، سه ستون، Golden Signals و معماری ابزارها | مطالعه و بررسی دستی Linux؛ هنوز نیازی به راه‌اندازی کل stack نیست |
| ۵ | Prometheus، متریک زیرساخت و اپلیکیشن، Uptime Kuma | [Prometheus](manual/prometheus/)، [Node Exporter](manual/node-exporter/)، [Checkout Metrics](manual/checkout-metrics/)، [Uptime Kuma](manual/uptime-kuma/) |
| ۶ | Grafana، Data Source، داشبوردها | [Grafana](manual/grafana/) |
| ۷ | هشدارهای زیرساخت و اپلیکیشن، Email | [Grafana: Alerting](manual/grafana/) |
| ۸ | Logging متمرکز، تحلیل و retention | [Elasticsearch](manual/elasticsearch/)، [Kibana](manual/kibana/)، [Checkout Logging](manual/checkout-logging/)، [Filebeat](manual/filebeat/) |
| ۹ | APM و Distributed Tracing | [APM Server](manual/apm-server/)، [APM Demo](manual/apm-demo/) |
| ۱۰ | Incident Management و عیب‌یابی | [تمرین نهایی](manual/incident/) |

## معماری ساده

</div>

<div dir="ltr" align="left">

```mermaid
flowchart LR
  N[Node Exporter :9100] -->|scrape| P[Prometheus :9090]
  CM[Checkout Metrics :8082] -->|scrape| P
  P --> G[Grafana :3000]
  K[Uptime Kuma :3001] -->|HTTP check| CM
  CL[Checkout Logging :8080] --> L[Shared NDJSON logs]
  O[Order API :8081] --> PA[Payment API internal]
  O --> L
  PA --> L
  O --> A[APM Server :8200]
  PA --> A
  L --> F[Filebeat]
  F --> E[Elasticsearch :9200]
  A --> E
  E --> KB[Kibana :5601]
```

</div>

<div dir="rtl" align="right">

فلش‌های Metrics جریان داده را نشان می‌دهند؛ در عمل Prometheus از targetها داده را Pull می‌کند و Grafana از Prometheus کوئری می‌زند. در Logging، Filebeat فایل را می‌خواند و در Elasticsearch می‌نویسد. در Tracing، Agentها به APM Server ارسال می‌کنند.

## روش خودکار

</div>

<div dir="ltr" align="left">

```bash
git clone https://github.com/mahdinzb/observability-bootcamp.git
cd observability-bootcamp
bash setup-observability-lab.sh --help
# فقط تولید فایل‌ها در /opt، بررسی Docker، شبکه و پیش‌نیازها؛ بدون شروع کانتینر
sudo bash setup-observability-lab.sh
# اختیاری، دریافت ایمیج‌ها و ساخت برنامه‌های نمونه
sudo /opt/observability-lab/labctl.sh pull
# مرحله‌ای مطابق دوره
sudo /opt/observability-lab/labctl.sh up 5
sudo /opt/observability-lab/labctl.sh test 5
sudo /opt/observability-lab/labctl.sh up 6
sudo /opt/observability-lab/labctl.sh up 8
sudo /opt/observability-lab/labctl.sh test 8
sudo /opt/observability-lab/labctl.sh up 9
sudo /opt/observability-lab/labctl.sh test 9
```

</div>

<div dir="rtl" align="right">

اگر فقط می‌خواهید فایل‌های تولیدی را مشاهده کنید: `bash setup-observability-lab.sh --files-only --base-dir /tmp/observability-preview`. گزینه‌های دیگر و محدودیت‌ها در `--help` مستند شده‌اند. دستور `--start` کل stack را بالا می‌آورد؛ برای یادگیری پیشنهاد نمی‌شود.

## روش دستی (پیشنهاد دوره)

</div>

<div dir="ltr" align="left">

```bash
sudo mkdir /opt/observability-bootcamp
sudo chown "$(id -u):$(id -g)" /opt/observability-bootcamp
git clone https://github.com/mahdinzb/observability-bootcamp.git /opt/observability-bootcamp
cd /opt/observability-bootcamp/manual
```

</div>

<div dir="rtl" align="right">

دستورهای بالا فقط برای مسیر جدید هستند؛ اگر پوشه از قبل وجود دارد، mkdir/chown/clone را اجرا نکنید و از clone موجود استفاده کنید. می‌توانید در home کاربر هم clone کنید و مسیر نمونه‌ها را مطابق آن تغییر دهید. در [راهنمای کامل اجرای دستی](manual/README.md) مراحل پیش‌نیاز، شبکه و مسیر اجرای هر ابزار را دنبال کنید. برای هر Compose یک دستور مستقل `sudo docker compose up -d` داخل پوشه مربوطه خواهید داشت. دموها با `--build` ساخته می‌شوند. نیازی به اجرای اسکریپت کلی ندارید.

## پورت‌ها و دسترسی

از لپ‌تاپ مستقیماً با IP خصوصی VM وصل شوید؛ SSH tunnel لازم نیست. با `ip -br -4 addr` روی VM آدرس را پیدا کنید و در جدول به جای `VM_IP` قرار دهید. دستورات curl داخل VM همچنان از `127.0.0.1` استفاده می‌کنند. برای حالت فقط loopback و نکات امنیتی، [راهنمای دستی](manual/README.md) را ببینید.

| ابزار | آدرس از لپ‌تاپ در شبکه خصوصی |
| --- | --- |
| Prometheus | http://VM_IP:9090 |
| Node Exporter | http://VM_IP:9100/metrics |
| Checkout Metrics | http://VM_IP:8082/health |
| Uptime Kuma | http://VM_IP:3001 |
| Grafana | http://VM_IP:3000 |
| Elasticsearch | http://VM_IP:9200 |
| Kibana | http://VM_IP:5601 |
| Checkout Logging | http://VM_IP:8080/health |
| Filebeat | بدون پورت عمومی؛ ارسال به Elasticsearch |
| APM Server | http://VM_IP:8200 |
| Order API | http://VM_IP:8081/health |
| Payment API | فقط شبکه داخلی Docker |

## به‌روزرسانی نصب قبلی

`git pull` فقط ریپو را به‌روز می‌کند. در روش اسکریپت، فایل‌های ایجادشده در `/opt/<tool>` مستقل هستند. اسکریپت عمداً فایل‌های تغییرکرده را overwrite نمی‌کند. از فایل‌های نصب‌شده بکاپ بگیرید و فقط آدرس bind/listener را مطابق Compose جدید اصلاح کنید؛ سپس برای سرویس مربوطه `sudo docker compose up -d` بزنید. کانفیگ‌های داخلی و Volumeها را دست نزنید. [جزئیات مهاجرت](manual/README.md).

## نکات ضروری

- نام ابزارها و نسخه‌ها مطابق اسکریپت دوره حفظ شده‌اند؛ tag اصلی Uptime Kuma متحرک است و قبل از ضبط/آزمایش نسخه دقیق آن را ثبت کنید.
- رمز SMTP، توکن، اطلاعات کاربران یا لاگ‌های واقعی را در Git یا AI عمومی نگذارید؛ از فایل نمونه‌ی Grafana استفاده کنید.
- برای توقف از `docker compose stop` در پوشه ابزار استفاده کنید. `docker compose down -v` داده Volume را حذف می‌کند و در روند عادی لازم نیست.
- اگر محدودیت شبکه دارید، Mirror معتبر را بر اساس سیاست سازمان/محیط خود تنظیم کنید؛ این ریپو تنظیمات Docker daemon/DNS را تغییر نمی‌دهد.
- داشبوردها، Ruleها و Monitorها عمداً آماده نشده‌اند تا خود دانشجو آن‌ها را در فصل‌های مربوطه بسازد.

</div>
