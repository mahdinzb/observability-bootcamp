<div dir="rtl" align="right">

# Elasticsearch — فصل ۸

Elasticsearch داده‌های ساختاریافته لاگ/Trace را Index می‌کند تا بتوان جست‌وجو، فیلتر و aggregation انجام داد. در دوره از یک node استفاده می‌کنیم.

## پیش‌نیاز و اجرا

مرحله شبکه و `vm.max_map_count` را از [راهنمای اجرای دستی](../README.md) انجام دهید. فایل این ابزار حاوی:

- ایمیج `docker.elastic.co/elasticsearch/elasticsearch:9.6.0`.
- `discovery.type: single-node`: بدون ساخت Cluster چند node.
- `xpack.security.enabled: "false"`: فقط برای lab خصوصی. در Production امنیت، TLS و یوزر/دسترسی فعال لازم است.
- `mem_limit: 2g`: سقف حافظه کانتینرِ آموزشی؛ کوچک و نه sizing production.
- `0.0.0.0:9200:9200`: API از VM و شبکه خصوصی؛ از لپ‌تاپ `http://VM_IP:9200`؛ سایر کانتینرهای مشترک از `http://elasticsearch:9200`.
- named volume `elasticsearch_data`: داده روی restart می‌ماند.

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/elasticsearch
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose ps
sudo docker compose logs --tail=80
```

</div>

<div dir="rtl" align="right">

پس از آماده شدن:

</div>

<div dir="ltr" align="left">

```bash
curl -fsS http://127.0.0.1:9200/?pretty
curl -fsS 'http://127.0.0.1:9200/_cluster/health?wait_for_status=yellow&timeout=5s&pretty'
curl -fsS 'http://127.0.0.1:9200/_cat/indices?v'
curl -fsS 'http://127.0.0.1:9200/_data_stream?pretty'
```

</div>

<div dir="rtl" align="right">

Yellow در single node می‌تواند به دلیل replica تخصیص‌نیافته باشد؛ لزوماً خطای ingestion نیست. Red یا timed_out نیازمند بررسی است. Index/Data Stream پس از اولین داده از Filebeat/APM ایجاد می‌شود؛ نبودن آن قبل از ingestion طبیعی است.

## Retention و فضای دیسک

در این دوره retention را مفهومی توضیح بدهید. رشد لاگ تابع حجم رویداد و روزهای نگهداری است. به‌صورت پیش‌فرض اسکریپت policy حذف اختصاصی دوره ایجاد نمی‌کند؛ ممکن است policy پیش‌فرض ابزار یا data stream وجود داشته باشد. به کمک:

</div>

<div dir="ltr" align="left">

```bash
curl -fsS 'http://127.0.0.1:9200/_cat/indices?v&h=health,index,docs.count,store.size'
curl -fsS 'http://127.0.0.1:9200/_ilm/status?pretty'
curl -fsS 'http://127.0.0.1:9200/_ilm/policy?pretty'
curl -fsS 'http://127.0.0.1:9200/_data_stream/filebeat-*?pretty'
sudo docker system df
```

</div>

<div dir="rtl" align="right">

برای Log Retention از Kibana → Stack Management → Index Lifecycle Policies / Data Streams وضعیت policy مربوط را بررسی کنید؛ ساخت policy یا تغییر retention برای داده‌های واقعی خارج از این lab نیاز به تصمیم و تایید دارد. Rollover یعنی تغییر write index از نظر زمان یا اندازه؛ Delete زمان پاک‌شدن داده است. قبل از حذف، عمر داده، نسخه پشتیبان و اثر روی تیم را بررسی کنید. دستور حذف داده عمداً ارائه نشده است.

## Troubleshooting

- `vm.max_map_count` کم: sysctl روی host طبق راهنمای اصلی.
- Exit 137 یا OOM: Logs، `docker stats --no-stream` و RAM میزبان را ببینید؛ در صورت نیاز ابزارهای فصل قبلی را متوقف کنید.
- `elasticsearch:9200` resolve نمی‌شود: اعضای شبکه مشترک `sudo docker network inspect observability`.
- دیسک پر یا high watermark: `df -h` و فضای Docker؛ اگر data readonly شد علت کمبود فضا را حل کنید، بدون حذف کورکورانه data.
- `sudo docker compose stop` داده را حفظ می‌کند. Public exposure ممنوع.

مستندات: [Docker](https://www.elastic.co/docs/deploy-manage/deploy/self-managed/install-elasticsearch-docker-prod) · [Data streams](https://www.elastic.co/docs/manage-data/data-store/data-streams) · [ILM](https://www.elastic.co/docs/manage-data/lifecycle/index-lifecycle-management)

> توجه: `VM_IP` را با IPv4 خصوصی VM جایگزین کنید. فقط در شبکه lab ایزوله اجرا کنید؛ [راهنمای دسترسی و حالت loopback](../README.md).

</div>
