<div dir="rtl" align="right">

# Node Exporter — فصل ۵

هدف این ابزار Export کردن متریک‌های Linux میزبان (CPU، RAM، Disk، Network و ...) در قالب Prometheus است. خود Exporter داده تاریخی یا داشبورد ندارد.

## راه‌اندازی

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/node-exporter
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
curl -fsS http://127.0.0.1:9100/metrics | head -30
curl -fsS http://127.0.0.1:9100/metrics | grep '^node_memory_MemAvailable_bytes'
```

</div>

<div dir="rtl" align="right">

## نکات Compose

- ایمیج: `prom/node-exporter:v1.13.1`.
- `network_mode: host`: شبکه VM را مشاهده می‌کند و روی `0.0.0.0:9100` گوش می‌دهد. از لپ‌تاپ `http://VM_IP:9100/metrics` قابل دسترسی است.
- `pid: host`: namespace فرایندهای میزبان، برای هدف جمع‌آوری داده host.
- `/:/host:ro,rslave`: فایل‌سیستم میزبان در مسیر /host به‌صورت خواندنی mount می‌شود؛ rslave تغییرات mount زیرشاخه‌ها را از host به container منتقل می‌کند.
- `--path.rootfs=/host`: به exporter می‌گوید root میزبان از کجا قابل مشاهده است.
- این شیوه برای Docker Engine واقعی روی Linux VM است، نه Rootless/Desktop؛ به کانتینرهای ناشناخته چنین دسترسی ندهید.

## اتصال به Prometheus

در `../prometheus/prometheus.yml` باید Job زیر موجود باشد (نسخه کامل آن را دارد):

</div>

<div dir="ltr" align="left">

```yaml
  - job_name: node
    static_configs:
      - targets: ["127.0.0.1:9100"]
```

</div>

<div dir="rtl" align="right">

در UI Prometheus، `up{job="node"}` باید 1 باشد. چند metric نمونه:

- `node_cpu_seconds_total`: Counter زمان CPU بر حسب ثانیه برای mode/CPU.
- `node_memory_MemAvailable_bytes`: Gauge حافظه در دسترس (فقط Free نیست).
- `node_filesystem_avail_bytes`: فضای قابل استفاده filesystem؛ هنگام تحلیل نوع و mountpoint را بررسی کنید.
- `node_network_receive_bytes_total`: Counter بایت ورودی؛ rate آن نرخ بایت در ثانیه است.

## نمایش قطع و بازیابی

فقط روی همین محیط lab، `sudo docker compose stop` را اجرا کنید. پس از یک یا چند scrape وضعیت Job را مشاهده کنید. با `sudo docker compose start` دوباره آن را UP کنید. تاریخچه Prometheus جداست و توقف exporter تاریخچه را پاک نمی‌کند.

اگر target DOWN است، Logs، port 9100، listener و آدرس تنظیم‌شده در Prometheus را بررسی کنید.

مستندات: [node_exporter](https://github.com/prometheus/node_exporter#docker)

> توجه: `VM_IP` را با IPv4 خصوصی VM جایگزین کنید. فقط در شبکه lab ایزوله اجرا کنید؛ [راهنمای دسترسی و حالت loopback](../README.md).

</div>
