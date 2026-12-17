<div dir="rtl" align="right">

# APM Server — فصل ۹

Agentهای APM داخل اپلیکیشن، اطلاعات Transaction، Span، Error و متریک‌های APM را به APM Server می‌فرستند. APM Server آن‌ها را دریافت می‌کند و در Elasticsearch می‌نویسد؛ Kibana اطلاعات را نمایش می‌دهد.

## پیش‌نیاز

Elasticsearch و Kibana فصل ۸ در حال اجرا، شبکه observability مشترک. Filebeat برای ارتباط log/trace لازم است، اما برای ingest خود trace اجباری نیست.

## اجرا

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/apm-server
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=80 apm-server
curl -i http://127.0.0.1:8200/
```

</div>

<div dir="rtl" align="right">

ایمیج `docker.elastic.co/apm/apm-server:9.6.0` است. در کانتینر روی 0.0.0.0:8200 گوش می‌دهد تا سایر کانتینرهای همان شبکه به آن برسند؛ پورت میزبان روی `0.0.0.0:8200` منتشر شده و در شبکه خصوصی با `http://VM_IP:8200` قابل دسترسی است. نام `apm-server:8200` از داخل شبکه برای Agentها معتبر است. خروجی به `http://elasticsearch:9200` است. `-E` برای override تنظیمات و `-e` برای ارسال Logs به stderr است.

## آیا Elastic Package Registry لازم است؟

در این روش **Standalone APM Server نسخه 9.x** را اجرا می‌کنیم، نه Fleet-managed Elastic Agent/APM integration. از نسخه 9، Elasticsearch دارای قابلیت built-in apm-data برای مدیریت template/pipelineهای APM است؛ به این دلیل برای مسیر ingest standalone این lab نیازی به اجرای جداگانه Fleet یا Elastic Package Registry نداریم. در نسخه 8 و workflow مبتنی بر integration، نصب package و دسترسی به EPR می‌تواند بخشی از پیش‌نیاز باشد؛ این روش را با روش فصل ۹ یکی ندانید. [مستندات رسمی تغییرات APM 9](https://www.elastic.co/docs/solutions/observability/apm/upgrade-to-version-9).

این Compose صرفاً برای lab ایزوله است و secret token/auth و TLS ندارد. در Production ارسال امن و احراز هویت APM Agents و TLS/احراز هویت Elasticsearch را فعال کنید؛ آدرس را عمومی نکنید.

## تست Ingestion

پاسخ 200 به / نشان‌دهنده listener است، نه تضمین ذخیره‌سازی trace. [APM Demo](../apm-demo/) را اجرا و درخواست بسازید، سپس:

</div>

<div dir="ltr" align="left">

```bash
curl -fsS 'http://127.0.0.1:9200/_data_stream/traces-apm-*?pretty'
curl -fsS 'http://127.0.0.1:9200/traces-apm-*/_count?pretty'
```

</div>

<div dir="rtl" align="right">

کمی صبر کنید تا agent گزارش را batch کند و داده index/refresh شود. در Kibana → Observability → APM / Applications → Services، سرویس Order و Payment را مشاهده کنید. ممکن است برچسب منو در نسخه‌های مختلف تغییر کند.

### Troubleshooting

- listener up، ولی trace نیست: Agent enabled، Server URL، نام سرویس و network، Logs برنامه و APM Server، ES cluster health و Data Stream را بررسی کنید.
- DNS error: هر دو برنامه APM و Server باید عضو observability باشند.
- نسخه‌ها: ES، Kibana و APM Server هم‌نسخه‌ی 9.6.0 هستند؛ تنظیمات را بدون بررسی سازگاری به نسخه 8 منتقل نکنید.
- توقف: `sudo docker compose stop`؛ داده‌های APM در Elasticsearch ذخیره شده‌اند.

مستندات: [Standalone APM Server](https://www.elastic.co/docs/solutions/observability/apm/apm-server/binary) · [APM v9 changes](https://www.elastic.co/docs/solutions/observability/apm/upgrade-to-version-9)

> توجه: `VM_IP` را با IPv4 خصوصی VM جایگزین کنید. فقط در شبکه lab ایزوله اجرا کنید؛ [راهنمای دسترسی و حالت loopback](../README.md).

</div>
