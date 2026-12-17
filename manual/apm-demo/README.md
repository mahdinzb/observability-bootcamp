<div dir="rtl" align="right">

# APM Demo — فصل ۹

اپلیکیشن آموزشی دو سرویس Python/Flask، Order API و Payment API که با HTTP با هم صحبت می‌کنند. Instrumentation از قبل در app.py اضافه شده تا تمرکز دوره روی خواندن trace باشد نه برنامه‌نویسی Agent.

## فایل‌ها و توپولوژی

- `Dockerfile`: Python 3.12-slim، نصب requirements و اجرای app.py.
- `requirements.txt`: Flask، requests و Elastic APM Python Agent نسخه‌های مشخص‌شده در اسکریپت.
- `app.py`: رفتار بر اساس SERVICE_ROLE؛ ایجاد log، Transaction/Span و call سرویس دوم.
- `compose.yaml`: دو کانتینر با یک build context، service name مجزا و شبکه observability.

Order در پورت 8081 روی VM در دسترس است. Payment هیچ host port ندارد و با نام `payment-api:8080` از Order قابل دسترسی است. هر دو به APM Server با نام `apm-server:8200` داده می‌فرستند و فایل لاگ را در directory مشترک `../observability-logs` می‌نویسند.

## راه‌اندازی

ابتدا [APM Server](../apm-server/) و Logging stack را اجرا کنید. برای build به رجیستری Python و PyPI دسترسی لازم است.

</div>

<div dir="ltr" align="left">

```bash
cd /opt/observability-bootcamp/manual/apm-demo
mkdir -p ../observability-logs
sudo docker compose config --quiet
sudo docker compose up -d --build
sudo docker compose ps
curl -i http://127.0.0.1:8081/health
```

</div>

<div dir="rtl" align="right">

`ELASTIC_APM_TRANSACTION_SAMPLE_RATE=1.0` برای ثبت کامل نمونه‌های مصنوعی lab است؛ در بار واقعی باید sampling را طراحی کرد. config مرکزی غیرفعال است و Body و Header capture طبق Dockerfile غیرفعال‌اند. هیچ اطلاعات واقعی کاربر را در trace/log وارد نکنید.

## درخواست‌های آزمایشی

</div>

<div dir="ltr" align="left">

```bash
curl -i http://127.0.0.1:8081/order/normal
curl -i http://127.0.0.1:8081/order/slow
curl -i http://127.0.0.1:8081/order/fail
```

</div>

<div dir="rtl" align="right">

| مسیر | HTTP هدف | توضیح |
| --- | --- | --- |
| /health | 200 | آماده بودن Order |
| /order/normal | 200 | Order → Payment موفق |
| /order/slow | 200 | Payment حدود 1.9 ثانیه تأخیر مصنوعی |
| /order/fail | 502 | Payment عمداً 500 می‌دهد و Order آن را 502 پاسخ می‌دهد |

پاسخ Order دارای `trace_id` است. Trace ID را ذخیره کنید و در Kibana APM دنبال کنید. یک درخواست بین چند سرویس یک trace، عملیات سطح سرویس transaction و بخش‌های کوچک‌تر مانند call HTTP یا simulate payment یک span هستند. Trace به کمک context propagation درخواست Order و Payment را مرتبط می‌کند.

## مشاهده در Kibana

1. در Services، order-api و payment-api را پیدا کنید. اگر خالی است چند درخواست تکرار کنید و منتظر ingestion بمانید.
2. در order-api → Transactions درخواست slow یا fail را انتخاب کنید.
3. Waterfall را بخوانید؛ زمان کل Order برابر مجموع ساده‌ی همه spanها نیست و spanها ممکن است تو‌در‌تو یا هم‌زمان باشند.
4. سهم تأخیر Payment را از زمان خود Order تفکیک کنید.
5. Error مربوط به Payment 500 و پاسخ Order 502 را ببینید.
6. Trace ID را در Discover با Data View `filebeat-*` فیلتر کنید:

</div>

<div dir="ltr" align="left">

```text
trace.id: "REPLACE_WITH_TRACE_ID"
```

</div>

<div dir="rtl" align="right">

فایل‌های زیر با همان Trace ID برای correlation قابل جست‌وجو هستند:

</div>

<div dir="ltr" align="left">

```bash
sudo tail -n 10 ../observability-logs/order-api.ndjson
sudo tail -n 10 ../observability-logs/payment-api.ndjson
sudo docker compose logs --tail=80 order-api payment-api
```

</div>

<div dir="rtl" align="right">

برای تست اختیاری دقیق، `sudo bash ../observability-lab/labctl.sh test 9` این موارد را کنترل می‌کند: status codeهای مورد انتظار، وجود trace در Elasticsearch همراه با هر دو service.name و وجود لاگ مرتبط با Trace ID در Filebeat. این دستور درخواست آزمایشی به برنامه مصنوعی می‌فرستد.

## Troubleshooting

- خطای build: Pull پایه Python و اتصال به PyPI، فضای دیسک و dependency logs.
- Order → 502 در mode normal: وضعیت Payment، DNS روی شبکه observability، Logs payment-api.
- Trace ID خالی یا trace دیده نمی‌شود: log Agent/APM Server، service name/config، health Elasticsearch و بازه زمانی.
- APM دیده می‌شود ولی log correlation خالی: Filebeat، file mount، Data View، Trace ID و time range.
- `sudo docker compose stop` دو سرویس را متوقف می‌کند؛ فایل‌های لاگ/ES حفظ می‌شوند.

مستندات: [Elastic APM Python Agent](https://www.elastic.co/docs/reference/apm/agents/python)

## دسترسی از لپ‌تاپ

روی شبکه خصوصی ایزوله، آدرس `http://VM_IP:8081/health` قابل استفاده است؛ داخل VM دستورات curl همچنان با loopback اجرا می‌شوند. [راهنمای شبکه](../README.md).

</div>
