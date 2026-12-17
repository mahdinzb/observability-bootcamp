<div dir="rtl" align="right">

# راه‌اندازی دستی محیط lab

از اینجا به بعد **بدون اجرای اسکریپت نصب** و تنها با Compose و چند دستور Linux پیش می‌رویم. هر پوشه مستقل است؛ گزینه‌ها مطابق فایل اصلی دوره هستند.

## ۱. بررسی VM

همه‌ی فرمان‌های این بخش را روی VM خصوصی اجرا کنید. در ادامه فرض می‌کنیم ریپو در `/opt/observability-bootcamp` clone شده است؛ اگر مسیر دیگری دارید، مسیر واقعی خود را استفاده کنید.

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual
pwd
uname -s
sudo docker version
sudo docker compose version
sudo docker info --format '{{.OperatingSystem}} | {{json .SecurityOptions}}'
sudo docker context show
free -h
df -h
sudo docker info --format '{{.DockerRootDir}}'
```

</div>

<div dir="rtl" align="right">

Docker باید Native Linux، rootful و Local باشد. اگر Docker یا Compose نصب نیست، [راهنمای رسمی Ubuntu](https://docs.docker.com/engine/install/ubuntu/) را دنبال کنید. برای ابزارهای میزبانِ مورد نیاز در Ubuntu:

</div>

<div dir="ltr" align="left">

```bash
sudo apt update
sudo apt install -y git curl python3 procps
```

</div>

<div dir="rtl" align="right">

## ۲. ترتیب اجرای فصل‌ها

تا فصل ۵ نیازی به اجرای Docker Compose نیست؛ برای مفهوم مانیتورینگ دستی Linux می‌توانید `top`، `free -h`، `df -h`، `ss -lntp` و `uptime` را بررسی کنید. داده این فرمان‌ها وضعیت لحظه‌ای است و معمولاً تاریخچه‌ی آماده‌ی Prometheus را ندارید.

| مرحله | پوشه | پیش‌نیاز |
| --- | --- | --- |
| ۱ | [prometheus](prometheus/) | Docker |
| ۲ | [node-exporter](node-exporter/) | Prometheus برای Scrape |
| ۳ | [checkout-metrics](checkout-metrics/) | Python base image |
| ۴ | [uptime-kuma](uptime-kuma/) | Checkout برای HTTP Monitor |
| ۵ | [grafana](grafana/) | Prometheus؛ SMTP اختیاری برای فصل ۷ |
| ۶ | [elasticsearch](elasticsearch/) | Shared network و sysctl |
| ۷ | [kibana](kibana/) | Elasticsearch آماده |
| ۸ | [checkout-logging](checkout-logging/) | Shared log directory |
| ۹ | [filebeat](filebeat/) | Elasticsearch و فایل لاگ |
| ۱۰ | [apm-server](apm-server/) | Elasticsearch |
| ۱۱ | [apm-demo](apm-demo/) | APM Server، shared network و shared logs |

### اجرای عمومی یک ابزار

در هر پوشه‌ی مربوط به ابزار:

</div>

<div dir="ltr" align="left">

```bash
sudo docker compose config --quiet
sudo docker compose pull  # فقط برای ابزار با image آماده
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=80
```

</div>

<div dir="rtl" align="right">

برای اپلیکیشن‌های نمونه به‌جای pull از `sudo docker compose up -d --build` استفاده کنید. برای توقف `sudo docker compose stop` و برای شروع مجدد `sudo docker compose start`. در صورت تغییر Compose، با `up -d` تغییر را اِعمال کنید. `logs -f` با Ctrl+C متوقف می‌شود و کانتینر را متوقف نمی‌کند.

### فصل ۵

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/prometheus
sudo docker compose up -d
cd ../node-exporter
sudo docker compose up -d
cd ../checkout-metrics
sudo docker compose up -d --build
cd ../uptime-kuma
sudo docker compose up -d
```

</div>

<div dir="rtl" align="right">

پس از بالا آمدن Prometheus، در Targets منتظر سه Job با وضعیت UP بمانید. فایل کامل از پیش هر سه target را دارد. اگر می‌خواهید مانند مدرس از self-scrape شروع کنید، قبل از اولین اجرا طبق [README پرومتئوس](prometheus/) فایل اولیه را جایگزین کنید و سپس targetها را مرحله‌ای اضافه کنید.

### فصل ۶ و ۷

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/grafana
sudo docker compose up -d
```

</div>

<div dir="rtl" align="right">

Data Source و Dashboard و Alert را از UI ایجاد کنید. تنظیم SMTP جداگانه توضیح داده شده است و برای اجرای عادی لازم نیست.

### پیش‌نیاز اختصاصی فصل ۸ و ۹

برخی کانتینرها از DNS داخلی Docker استفاده می‌کنند. `observability` یک شبکه bridge خارجی برای Elasticsearch، Kibana، Filebeat و APM است؛ این شبکه قبل از Compose باید وجود داشته باشد. فقط یک بار آن را ایجاد کنید:

</div>

<div dir="ltr" align="left">

```bash
sudo docker network ls
sudo docker network inspect observability
# فقط اگر شبکه وجود ندارد:
sudo docker network create --driver bridge observability
```

</div>

<div dir="rtl" align="right">

اگر شبکه از قبل وجود دارد، مطمئن شوید `Driver` برابر `bridge` است و متعلق به همین محیط lab است؛ شبکه دیگری را حذف نکنید.

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual
mkdir -p observability-logs
sysctl -n vm.max_map_count
```

</div>

<div dir="rtl" align="right">

طبق [مستندات Elastic](https://www.elastic.co/docs/deploy-manage/deploy/self-managed/install-elasticsearch-docker-prod)، اگر مقدار کمتر از 1048576 بود، در VM اختصاصی آن را بالا ببرید. اگر تنظیم دیگری دارید ابتدا بررسی کنید. برای تنظیم موقت:

</div>

<div dir="ltr" align="left">

```bash
sudo sysctl -w vm.max_map_count=1048576
```

</div>

<div dir="rtl" align="right">

برای ماندگاری بعد از reboot، فقط در صورت نداشتن تنظیم متعارض:

</div>

<div dir="ltr" align="left">

```bash
echo 'vm.max_map_count=1048576' | sudo tee /etc/sysctl.d/90-observability-lab.conf
sudo sysctl --system
sysctl -n vm.max_map_count
```

</div>

<div dir="rtl" align="right">

این تغییر در میزبان Linux اعمال می‌شود، نه داخل کانتینر. اگر مقدار فعلی بزرگ‌تر است آن را کم نکنید.

### فصل ۸

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/elasticsearch
sudo docker compose up -d
curl -fsS 'http://127.0.0.1:9200/_cluster/health?wait_for_status=yellow&timeout=5s'
# پس از آماده شدن Elastic:
cd ../kibana
sudo docker compose up -d
cd ../checkout-logging
sudo docker compose up -d --build
cd ../filebeat
sudo chown root:root filebeat.yml
sudo chmod 644 filebeat.yml
sudo docker compose up -d
```

</div>

<div dir="rtl" align="right">

زمان راه‌اندازی Elastic و Kibana چند دقیقه طول می‌کشد؛ اگر curl در اولین تلاش خطا داد، Logs را بررسی و دوباره تست کنید. Filebeat تنظیمات و مسیر خواندن لاگ را در README خودش توضیح می‌دهد.

### فصل ۹

Elasticsearch و Kibana و Filebeat باید در حال اجرا باشند:

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/apm-server
sudo docker compose up -d
curl -i http://127.0.0.1:8200/
cd ../apm-demo
sudo docker compose up -d --build
curl -i http://127.0.0.1:8081/order/normal
```

</div>

<div dir="rtl" align="right">

با این ترتیب، داده trace و log قابل مشاهده می‌شود. در این نسخه از standalone APM Server نسخه 9 استفاده می‌کنیم و Fleet/Elastic Package Registry مبنای این lab نیستند. [توضیح بیشتر](apm-server/).

## ۳. اتصال از سیستم شخصی

سرویس‌های منتشرشده روی `0.0.0.0` (همه رابط‌های IPv4 VM) گوش می‌دهند. از سیستم شخصی روی شبکه خصوصی و ایزوله مستقیماً به IP ماشین وصل شوید. روی VM:

</div>

<div dir="ltr" align="left">

```bash
ip -br -4 addr
```

</div>

<div dir="rtl" align="right">

از مرورگر لپ‌تاپ `http://VM_IP:9090` برای Prometheus، `http://VM_IP:3000` برای Grafana، `http://VM_IP:3001` برای Kuma و `http://VM_IP:5601` برای Kibana را باز کنید؛ VM_IP را با IP واقعی عوض کنید. [جدول همه پورت‌ها](../README.md) در README اصلی است.

**امنیت:** Elasticsearch و APM بدون احراز هویت هستند و سایر ابزارها ممکن است اطلاعات میزبان را نمایش دهند. شبکه را محدود به میزبان و کلاینت‌های مورد اعتماد کنید؛ از port forwarding روتر، IP عمومی و شبکه مشترک غیرقابل اعتماد استفاده نکنید. برای پورت‌های منتشرشده Docker، محدودیت دسترسی را در سطح شبکه یا قواعد مناسب Docker برقرار کنید. [مستندات Docker](https://docs.docker.com/engine/network/port-publishing/).

### حالت اختیاری فقط loopback

برای محیطی که نمی‌توانید شبکه را ایزوله کنید، قبل از startup آدرس‌های listener در Compose سرویس‌های host-network (Prometheus، Node Exporter، Grafana و Kuma) و بخش `ports` در شش Compose دیگر را از `0.0.0.0` به `127.0.0.1` برگردانید. آدرس listener داخل کانتینر APM Server و ارتباطات داخلی را تغییر ندهید. سپس از لپ‌تاپ تونل بسازید؛ کاربر و IP را جایگزین کنید:

</div>

<div dir="ltr" align="left">

```bash
ssh -N \
  -L 9090:127.0.0.1:9090 \
  -L 9100:127.0.0.1:9100 \
  -L 3000:127.0.0.1:3000 \
  -L 3001:127.0.0.1:3001 \
  -L 5601:127.0.0.1:5601 \
  -L 9200:127.0.0.1:9200 \
  -L 8200:127.0.0.1:8200 \
  -L 8080:127.0.0.1:8080 \
  -L 8081:127.0.0.1:8081 \
  -L 8082:127.0.0.1:8082 \
  SSH_USER@VM_IP
```

</div>

<div dir="rtl" align="right">

در حالت tunnel، مرورگر را روی `http://localhost:3000` برای Grafana، `http://localhost:9090` برای Prometheus و به همین صورت سایر سرویس‌ها باز کنید. اگر پورت محلی اشغال است، پورت سمت چپ را تغییر دهید. Ctrl+C تونل را می‌بندد؛ سرویس‌های VM باقی می‌مانند.

### مهاجرت از نصب قبلی اسکریپت

اگر ابزارها از قبل زیر `/opt/<tool>` نصب شده‌اند، دریافت تغییرات ریپو به‌صورت خودکار روی آن‌ها اعمال نمی‌شود. نمونه برای Prometheus:

</div>

<div dir="ltr" align="left">

```bash
cd /opt/prometheus
sudo cp -n compose.yaml compose.yaml.pre-lan.bak
sudoedit compose.yaml # فقط --web.listen-address=0.0.0.0:9090
sudo docker compose config --quiet
sudo docker compose up -d # فقط اگر قصد اجرای همین ابزار را دارید
```

</div>

<div dir="rtl" align="right">

همین کار را با مقایسه Compose جدید هر ابزار در `manual/` انجام دهید. فایل‌های فعال، SMTP، prometheus.yml، کانفیگ‌ها و Volumeهای موجود را overwrite نکنید. در روش دستی کافی است تغییرات ریپو را دریافت کنید و برای ابزار موردنظر `docker compose up -d` بزنید. آدرس‌های داخلی scrape، Data Source، Monitorها و curlهای VM همچنان loopback باقی می‌مانند.

## ۴. بررسی خطاهای عمومی

- `sudo docker compose config --quiet`: بررسی syntax و interpolation فایل‌ها، بدون اجرای کانتینر.
- `sudo docker compose ps -a`: وضعیت، restart و پورت.
- `sudo docker compose logs --tail=100`: علت خطای شروع برنامه.
- `sudo ss -lntp`: پورت‌های اشغال.
- `sudo docker stats --no-stream` و `sudo docker system df`: RAM و فضای مصرفی Docker.
- خطاهای 403/404 هنگام Pull: نام registry، repository و tag، دسترسی اینترنت/mirror را بررسی کنید؛ برای ایمیج‌های Elastic رجیستری `docker.elastic.co` مستقیم است. Mirror مخصوص Docker Hub الزاماً رجیستری Elastic را پوشش نمی‌دهد.
- `container name already in use`: روش خودکار یا پروژه دیگری ممکن است کانتینر هم‌نام ایجاد کرده باشد. با `docker inspect CONTAINER` مالکیت را ببینید؛ کورکورانه حذف نکنید.
- `permission denied`: از sudo در VM استفاده کنید؛ فایل Filebeat باید root-owned و بدون اجازه نوشتن برای group/others باشد.
- `network observability declared as external, but could not be found`: مرحله ساخت شبکه را انجام دهید.
- `curl: (7)`: آمادگی سرویس، پورت، IP VM، دسترسی شبکه/فایروال و در صورت استفاده SSH tunnel را بررسی کنید. در Windows می‌توانید `Test-NetConnection VM_IP -Port 9090` را اجرا کنید.
- وقتی RAM کم است، فصل‌های قبلی را با stop متوقف کنید؛ برای فصل ۹ Logging stack باید فعال بماند.

## ۵. ابزار کمکی (اختیاری)

فایل [labctl.sh](observability-lab/labctl.sh) همان ابزار کنترلی اسکریپت اصلی است و از داخل همین ساختار مسیرهای relative را تشخیص می‌دهد. **برای روش دستی اجباری نیست**. پس از آماده‌سازی میزبان، می‌توانید با `sudo bash observability-lab/labctl.sh test 5` یا `test 8`/ `test 9` مسیر داده را تست کنید. راهنمای [ابزار کمکی](observability-lab/).

برای خاموش کردن همه کانتینرهای همین پروژه بدون حذف داده، فقط اگر همین نسخه دستی را راه‌اندازی کرده‌اید: `sudo bash observability-lab/labctl.sh stop all`. یا به‌صورت دستی از آخرین ابزار به اولین ابزار `docker compose stop` بزنید.

</div>
