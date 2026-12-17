<div dir="rtl" align="right">

# Filebeat — فصل ۸

Filebeat نقش Agent در خواندن فایل لاگ را بازی می‌کند و رخدادهای parse‌شده را به Elasticsearch می‌فرستد؛ Kibana داده را مستقیم از فایل نمی‌خواند.

## پیش‌نیاز

- Elasticsearch [در حال اجرا](../elasticsearch/).
- [Checkout Logging](../checkout-logging/) فایل تولید کند.
- شبکه bridge مشترک `observability` وجود داشته باشد.
- `../observability-logs` همان دایرکتوری مشترک است.

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/filebeat
mkdir -p ../observability-logs
sudo chown root:root filebeat.yml
sudo chmod 644 filebeat.yml
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose up -d
sudo docker compose exec -T filebeat filebeat test config -e
sudo docker compose exec -T filebeat filebeat test output -e
sudo docker compose logs --tail=100 filebeat
```

</div>

<div dir="rtl" align="right">

ایمیج `docker.elastic.co/beats/filebeat:9.6.0` است. Filebeat به‌صورت root در container اجرا می‌شود تا فایل نمونه را بخواند؛ config و log directory هر دو read-only mount شده‌اند. بررسی مجوز config فعال مانده، عمداً از `--strict.perms=false` استفاده نمی‌کنیم.

## filebeat.yml

| بخش | کاربرد |
| --- | --- |
| filestream | دنبال کردن فایل‌های لاگ، ID ثابت و یکتا برای input |
| paths: /logs/*.ndjson | خواندن فایل‌های نمونه‌ی Checkout و Order/Payment |
| parsers.ndjson | parse هر سطر JSON؛ target خالی فیلدها را در ریشه می‌گذارد |
| add_error_key | مشخص شدن خطای parse JSON |
| timestamp processor | تبدیل event_time به @timestamp طبق layout زمان |
| output.elasticsearch | ارسال به `http://elasticsearch:9200` در شبکه مشترک |
| filebeat_data | Volume نگهداری state/registry موقعیت فایل‌ها |

در Filebeat جدید با growing fingerprint، فایل کوچک هم به‌تدریج قابل شناسایی است؛ شرط انتظار برای رسیدن فایل به حداقل ثابت 1024 بایت مربوط به رفتار قدیمی‌تر یا غیرفعال کردن growing است. برای دمو چند درخواست بسازید تا داده کافی در Discover داشته باشید. [مستندات file identity](https://www.elastic.co/docs/reference/beats/filebeat/file-identity).

## تست انتها به انتها

</div>

<div dir="ltr" align="left">

```bash
curl -i http://127.0.0.1:8080/checkout/fail
for i in {1..8}; do curl -fsS http://127.0.0.1:8080/checkout >/dev/null; done
sudo wc -c ../observability-logs/demo.ndjson
sudo docker compose logs --tail=80
curl -fsS 'http://127.0.0.1:9200/_data_stream/filebeat-*?pretty'
curl -fsS 'http://127.0.0.1:9200/filebeat-*/_count?pretty'
```

</div>

<div dir="rtl" align="right">

Data stream ممکن است پس از اولین ارسال و Refresh ساخته شود. صرفاً بالا بودن container کافی نیست. در [Kibana Discover](../kibana/) Data View با `filebeat-*` و @timestamp ایجاد کرده و Request ID درخواست ناموفق را جست‌وجو کنید. این قوی‌تر از چک کردن تعداد کل سندهاست.

## مسیر عیب‌یابی

1. Source: `curl` اپلیکیشن، `sudo ls -l ../observability-logs` و `tail`؛ آیا فایل جدید ایجاد می‌شود؟
2. Agent: `docker compose ps`، `logs`، `test config`، `test output`.
3. Network: آیا ES و Filebeat عضو شبکه observability هستند؟
4. Storage: health Elastic، Data Stream و Count.
5. UI: Data View، time range، timestamp و KQL.
6. خطای permission: root owner و نبود group/world write در filebeat.yml؛ تغییر Config با recreate تا mount inode تازه خوانده شود.

پاک کردن registry راه‌حل اولیه نیست؛ ممکن است باعث بازخوانی و duplicate log شود. توقف `sudo docker compose stop` registry را حذف نمی‌کند.

مستندات: [Filebeat Docker](https://www.elastic.co/docs/reference/beats/filebeat/running-on-docker) · [Filestream](https://www.elastic.co/docs/reference/beats/filebeat/filebeat-input-filestream)

</div>
