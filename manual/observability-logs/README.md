<div dir="rtl" align="right">

# دایرکتوری مشترک لاگ (Runtime)

این پوشه در Git فقط README دارد. هنگام اجرای برنامه‌ها فایل‌های زیر ساخته می‌شوند:

- `demo.ndjson`: Checkout Logging (فصل ۸)
- `order-api.ndjson` و `payment-api.ndjson`: APM Demo (فصل ۹)

Mount از دید برنامه‌ها read-write و از دید Filebeat read-only است. مسیر واقعی در روش دستی `/opt/observability-bootcamp/manual/observability-logs` (یا محل clone شما) است. در روش اسکریپت پیش‌فرض `/opt/observability-logs` است.

فایل‌های runtime، credential، PII و دادهٔ واقعی را Commit نکنید. داده نمونه نیز نیاز به مدیریت حجم و نگهداری دارد. فایل‌ها عمداً در gitignore قرار دارند.

</div>
