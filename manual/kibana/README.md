<div dir="rtl" align="right">

# Kibana — فصل ۸ و ۹

Kibana رابط کار با داده‌های Elasticsearch است. در این دوره برای Discover، KQL، ساخت یک Visualization ساده و APM استفاده می‌شود.

## راه‌اندازی

ابتدا [Elasticsearch](../elasticsearch/) باید آماده باشد.

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/kibana
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=80
curl -fsS http://127.0.0.1:5601/api/status
```

</div>

<div dir="rtl" align="right">

`docker.elastic.co/kibana/kibana:9.6.0` با نسخه Elastic یکسان است؛ `ELASTICSEARCH_HOSTS` نام سرویس در شبکه bridge مشترک observability است. `mem_limit: 2g` و پورت 5601 روی همه رابط‌های IPv4 VM منتشر می‌شود. پس از چند دقیقه وضعیت API باید available شود. از لپ‌تاپ در شبکه خصوصی `http://VM_IP:5601` را باز کنید.

## Discover، پس از شروع Filebeat

1. [Checkout Logging](../checkout-logging/) و [Filebeat](../filebeat/) را اجرا کنید و حداقل چند درخواست موفق و ناموفق بزنید.
2. در Discover یک Data View با pattern `filebeat-*` بسازید و `@timestamp` را به عنوان Time field انتخاب کنید.
3. بازه زمانی Last 15 minutes و Refresh را بررسی کنید.
4. ستون‌های `service.name`، `log.level`، `message`، `http.request.id` و `http.response.status_code` را اضافه کنید.
5. KQL را در نوار جست‌وجو امتحان کنید:

</div>

<div dir="ltr" align="left">

```text
service.name: "checkout-demo"
log.level: "error"
http.response.status_code: 503
http.request.id: "REPLACE_WITH_REQUEST_ID"
service.name: "checkout-demo" and log.level: "error"
```

</div>

<div dir="rtl" align="right">

برای یک Request ID، رویدادهای دریافت، علت مصنوعی خطا و پایان را به ترتیب Timestamp ببینید. KQL برای فیلتر است، با Query DSL Elasticsearch فرق دارد.

## Visualization ساده

در Visualize Library → Lens (یا از Discover → Visualize)، Data View را روی filebeat-* قرار دهید. نمودار Count روی محور زمان بسازید و با Breakdown بر اساس `log.level` یا filter عدد 503 مقایسه کنید. هدف دیدن روند خطا، نه طراحی پیچیده Dashboard است. در APM فصل بعد از Applications/Services استفاده کنید.

## عیب‌یابی

- Server not ready yet: Logs Kibana، health Elastic، شبکه و انتظار کافی.
- Discover خالی: `curl .../filebeat-*/_count` از VM (URL را quote کنید)، Data View، KQL، Timestamp و time range.
- شمارش Data Stream با ظاهر Discover متفاوت: filter/time range را بررسی کنید؛ refresh indexing ممکن است کمی تأخیر داشته باشد.
- `sudo docker compose stop` توقف امن؛ Saved Objects در Elasticsearch هستند.

مستندات: [Discover](https://www.elastic.co/docs/explore-analyze/discover) · [KQL](https://www.elastic.co/docs/reference/query-languages/kql) · [Lens](https://www.elastic.co/docs/explore-analyze/visualize/lens)

> توجه: `VM_IP` را با IPv4 خصوصی VM جایگزین کنید. فقط در شبکه lab ایزوله اجرا کنید؛ [راهنمای دسترسی و حالت loopback](../README.md).

</div>
