<div dir="rtl" align="right">

# ابزار کمکی اختیاری: labctl.sh

این فایل از اسکریپت اصلی دوره استخراج شده و مسیرها را نسبت به خودش پیدا می‌کند. اجرای مرحله‌به‌مرحله Compose به این ابزار وابسته نیست. ابتدا [راهنمای اجرای دستی](../README.md) برای Docker، sysctl، شبکه و permissions را کامل کنید. از داخل پوشه manual:

</div>

<div dir="ltr" align="left">

```bash
bash observability-lab/labctl.sh --help
sudo bash observability-lab/labctl.sh validate
sudo bash observability-lab/labctl.sh status
```

</div>

<div dir="rtl" align="right">

| دستور بعد از labctl.sh | کاربرد |
| --- | --- |
| pull | Pull ایمیج ابزارها و پایه‌ها و build سه بخش برنامه‌ها |
| up 5 / up kuma | راه‌اندازی متریک‌ها + Kuma / فقط Kuma |
| up 6 / up 7 | Metrics + Grafana |
| up 8 | Logging stack |
| up 9 | Logging + APM |
| up all | تمام stack |
| test 5 / test 6 / test kuma | تست دسترسی و متریک‌ها (test 5 انتظار ۳ target UP و Kuma فعال دارد) |
| test 8 | تست ingestion لاگ و Request ID |
| test 9 | تست APM دو سرویس و ارتباط log/trace |
| traffic | اجرای درخواست‌های موفق و ناموفق روی Checkout Metrics |
| load | 80 درخواست کند با 8 کلاینت هم‌زمان، فقط در lab |
| stop all | توقف پروژه‌ها بدون حذف Volume |

مثال تست:

</div>

<div dir="ltr" align="left">

```bash
sudo bash observability-lab/labctl.sh test 5
sudo bash observability-lab/labctl.sh test 8
sudo bash observability-lab/labctl.sh test 9
```

</div>

<div dir="rtl" align="right">

تست‌ها برای stackهای بالا آمده هستند و وضعیت داشبورد دستی، Contact point و مانیتورهای تنظیم‌شده Kuma را خودکار تأیید نمی‌کنند. `up all` تمام پروژه‌ها را اجرا می‌کند، اگر RAM محدود دارید از Compose جداگانه استفاده کنید. برای بررسی خطا پیام دقیق تست و Logs ابزار مرتبط را بخوانید و از اجرای کورکورانه reset یا حذف Volume پرهیز کنید.

اگر خطا درباره اجرای setup دیدید، منظور آماده بودن پیش‌نیازهاست؛ در روش دستی نیازی نیست اسکریپت نصب را اجرا کنید. اگر container متعلق به مسیر نصب دیگر است، ادامه ندهید؛ ابتدا مالکیت و داده‌ها را بررسی کنید.

</div>
