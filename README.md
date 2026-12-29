<p align="center">
  <img src="docs/screenshots/dawam-icon.svg" alt="أيقونة تطبيق دوام (Dawam)" width="88" height="88" />
</p>

<h1 align="center">دوام (Dawam) · نظام الحضور والانصراف على Android</h1>

<p align="center">
  <strong>تطبيق Android للحضور والانصراف عبر الإنترنت بواجهة Aurora Glass (عربي RTL / إنجليزي LTR) مبني بـ Flutter و Supabase.</strong>
</p>

<p align="center">
  <a href="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml">
    <img src="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml/badge.svg?branch=main" alt="حالة اختبارات GitHub Actions CI" />
  </a>
  <img src="https://img.shields.io/badge/Android-1.0.0%2B3%20(minSdk%2024%20%7C%20targetSdk%2036)-4F46E5" alt="إصدار أندرويد 1.0.0+3" />
  <img src="https://img.shields.io/badge/Flutter-3.44.4%20%7C%20Dart%203.12.2-02569B" alt="Flutter 3.44.4" />
  <img src="https://img.shields.io/badge/Supabase-PG%2017%20%2B%20RLS%20%2B%20Edge%20Functions-10B981" alt="Supabase PostgreSQL 17 وRLS" />
</p>

<p align="center">
  <a href="README.en.md"><strong>English README</strong></a> ·
  <a href="https://dawam.minaromany.online/">الموقع العام</a> ·
  <a href="https://dawam.minaromany.online/privacy">سياسة الخصوصية</a> ·
  <a href="https://github.com/MinaRomanyBoles/Dawam/releases">إصدارات GitHub (مسودة خاصة حتى النشر)</a> ·
  <a href="docs/guides/manager-guide-ar.md">دليل المدير</a> ·
  <a href="docs/guides/employee-guide-ar.md">دليل الموظف</a>
</p>

---

## نظرة عامة

**دوام** تطبيق حضور وانصراف مخصّص لمنصة **Android** (`com.dawam.dawam` · الإصدار الإنتاجي الحالي `1.0.0+3` على الالتزام `fcb413e`)، يجمع بين **مسار المدير** لإدارة الشركات والفروع والموظفين والورديات والتقارير والإغلاق الشهري، و**مسار الموظف** لتسجيل الحضور والانصراف مباشرة برقم الموظف ورمز PIN دون الحاجة لإنشاء حساب بريد إلكتروني.

- **توقيت الخادم فقط (`Africa/Cairo`)**: تُسجَّل جميع الحركات وتُحسب الورديات (بما فيها الورديات الليلية العابرة لمنتصف الليل وتغييرات التوقيت الصيفي) على الخادم بتوقيت القاهرة.
- **تحقق مرن لكل فرع**: جلسات حضور لكل فرع مع خيارات مستقلة لرمز **QR** (مع التدوير الفوري والروابط العميقة `dawam://branch?token=...`) وموقع **GPS عند الطلب في المقدمة فقط** بنطاق تحقق قابل للتخصيص لكل فرع (الافتراضي `50 مترًا` أو أي عدد صحيح موجب مع زر إعادة التعيين إلى `50 م`).
- **إيصال موثّق واسترداد آمن**: حفظ اسم الفرع تاريخيًا في كل حركة، واسترجاع الإيصال المجهول (`T15`) عند انقطاع الشبكة بعد الحفظ دون تكرار الحركة.
- **عزل كامل للشركات والأمان**: Row Level Security (RLS) مفعّل على جميع الجداول العامة (`26/26`)، صفر دوال RPC متاحة لـ `anon`، وتجزئة رموز PIN في `employee_secrets` بدون أي سياسات قراءة مباشرة، مع قفل فوري لمسار المدير عند الانتقال للخلفية (`Q16`).
- **حدود النطاق الصريحة**: دوام مخصّص **لتسجيل ومتابعة الحضور والانصراف وحساب الوقت فقط**؛ **لا يتضمن التطبيق أي رواتب أو خصومات مالية أو عمولات أو أنظمة كشوف مرتبات (No Payroll)**، ولا يعمل دون اتصال بالإنترنت، ولا يجمع موقع GPS في الخلفية.

---

## معرض الشاشات الحقيقية من التطبيق

جميع الصور أدناه مُلتقطة مباشرةً من تطبيق Flutter الفعلي (`DawamApp` بسمة **Aurora Glass** الفاتحة؛ لا يعتمد التطبيق وضعًا داكنًا حاليًا) على محاكي Android مقابل بيئة Supabase محلية معزولة وببيانات اختبار اصطناعية بالكامل دون أي رموز QR حية أو بيانات خاصة.

| الترحيب (عربي RTL) | دخول المدير + Google (EN LTR) | لوحة متابعة المدير (عربي RTL) |
| :---: | :---: | :---: |
| <img src="docs/screenshots/01-welcome-ar.png" alt="شاشة الترحيب في تطبيق دوام بالعربية مع خيارات تسجيل الحضور ومسح QR ودخول المدير" width="240" /> | <img src="docs/screenshots/02-manager-sign-in-en.png" alt="شاشة تسجيل دخول المدير بالإنجليزية متضمنة خيار Continue with Google" width="240" /> | <img src="docs/screenshots/03-dashboard-ar.png" alt="لوحة متابعة المدير بالعربية تعرض ملخص الحاضرين والغائبين والحركات التي تحتاج مراجعة" width="240" /> |

| نطاق التحقق الجغرافي للفرع (AR) | دليل الموظفين (EN LTR) | جلسة الفرع وإعدادات QR/GPS (AR) |
| :---: | :---: | :---: |
| <img src="docs/screenshots/04-branch-radius-ar.png" alt="شاشة تعديل الفرع وإعداد نطاق التحقق الجغرافي المخصص 75 مترًا مع زر الإرجاع إلى 50 مترًا" width="240" /> | <img src="docs/screenshots/05-employees-en.png" alt="قائمة موظفي الشركة بالإنجليزية مع البحث والتصفية بالفرع والإضافة والاستيراد" width="240" /> | <img src="docs/screenshots/06-branch-session-ar.png" alt="شاشة جلسة الفرع بالعربية مع خيارات تفعيل QR وGPS ونطاق 75 مترًا بدون رمز QR حي" width="240" /> |

| تسجيل حركة الموظف (AR) | إيصال الحركة الموثّق (AR) | رفض خارج النطاق S03 (EN LTR) |
| :---: | :---: | :---: |
| <img src="docs/screenshots/07-employee-punch-ar.png" alt="شاشة تسجيل حضور وانصراف الموظف برقم الموظف ورمز PIN بالعربية" width="240" /> | <img src="docs/screenshots/08-punch-receipt-ar.png" alt="شاشة إيصال الحركة المكتمل بتوقيت القاهرة واسم الفرع التاريخي دون كشف إحداثيات خام" width="240" /> | <img src="docs/screenshots/09-outside-range-en.png" alt="شاشة رفض الحركة خارج النطاق S03 تعرض المسافة والنطاق المعتمد للفرع دون كشف إحداثيات الفرع" width="240" /> |

| التقارير والإضافي وتصدير CSV (AR) | إغلاق الشهر لكل فرع (EN LTR) | |
| :---: | :---: | :---: |
| <img src="docs/screenshots/10-reports-ar.png" alt="شاشة نتائج التقارير بالعربية مع عرض الإضافي قبل وبعد الوردية وزر تصدير CSV" width="240" /> | <img src="docs/screenshots/11-month-closure-en.png" alt="شاشة إغلاق الشهر للفرع بالإنجليزية مع عرض موانع الإغلاق القادمة من الخادم" width="240" /> | |

---

## الأدوار والقدرات الرئيسية

### 1. مسار المدير
- **المصادقة والقفل الفوري (`Q15`, `Q16`)**: التسجيل وتأكيد البريد والاستعادة عبر Resend SMTP (`noreply@dawam.minaromany.online`)، و**تسجيل الدخول عبر Google** بمتصفح النظام (PKCE، نطاقات الهوية الأساسية فقط `openid`, `email`, `profile`)، وقفل فوري للمدير عند مغادرة التطبيق أو فتح منتقي ملفات النظام مع فك القفل عبر بصمة/قفل الجهاز (`local_auth`) أو إعادة الدخول.
- **الشركات والفروع والأقسام**: دعم تعدد الشركات بحساب مدير واحد مع عزل كامل وتجاهل الردود المتقادمة عند التبديل (`T02`)، وإعداد إحداثيات كل فرع ونطاقه المسموح بالمتر (`verification_radius_m`) بقفل تفاؤلي (`033` — `version_required`/`version_conflict`).
- **الموظفون والاستيراد الذري**: إضافة فردية (حتى 100 موظف نشط/شركة) أو استيراد **CSV / Excel** بمعاينة كاملة لأخطاء الصفوف واعتماد ذري في معاملة واحدة (كل الصفوف أو لا شيء)، ورموز PIN عشوائية من 6 خانات تُعرض مرة واحدة فقط، وتغيير تكليف مؤرّخ (نقل/إنهاء خدمة/إعادة توظيف) يحافظ على التاريخ.
- **الجداول والورديات والاستثناءات**: أولوية واضحة (استثناء اليوم → جدول الموظف → الفرع → الشركة)، دعم الورديات الليلية وانتقالات التوقيت الصيفي بالقاهرة (`T19`, `T20`)، وإدارة الإجازات والعطلات والإعفاءات والمأموريات مع منع التعارض ومنع التعديل على الأشهر المغلقة.
- **المراجعة والتقارير والإغلاق الشهري**: لوحة متابعة ومركز تنبيهات يُستدركان تلقائيًا عبر `pg_cron` (`dawam-recover-due-work`) دون تحديث تلقائي للتقارير؛ تصحيحات يدوية موثّقة بالسبب والنسخة الأصلية؛ تقارير (**يومي**، **الحركات**، **الملخص**) بتحديث صريح وتصدير **CSV (UTF-8)** مطابق؛ وإغلاق وإعادة فتح شهري مستقل لكل فرع حسب موانع الخادم.

### 2. مسار الموظف
- **دون حساب بريد**: الدخول المباشر برقم الموظف العالمي ورمز PIN فقط، أو عبر رابط الفرع `dawam://branch?token=...` (يحدّد الفرع فقط دون تنفيذ حركة تلقائيًا أو كشف مسار المدير).
- **قواعد التحقق والمهل**: منع التكرار ومهلة 5 دقائق للنجاح ومنفصلة لتدرّج فشل التحقق، وفحص `≤ R` مقابل `> R` على الخادم قبل التقريب وفق `verification_radius_m` للفرع دون كشف إحداثيات الفرع، وتحديث تلقائي عند تغيّر سياسة الفرع (`policy_changed`).
- **الأذونات والخصوصية**: `INTERNET` و`ACCESS_NETWORK_STATE`، و`CAMERA` عند المسح فقط، و`ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` في المقدمة عند الطلب فقط (لا تتبع بالخلفية)، و`USE_BIOMETRIC` لفك قفل المدير؛ مع `allowBackup="false"` و`usesCleartextTraffic="false"` في الإصدار.

---

## البنية المعمارية

```mermaid
flowchart LR
  subgraph Android["تطبيق Android · Flutter (com.dawam.dawam)"]
    UI["Aurora Glass UI (AR RTL / EN LTR)<br/>GoRouter + flutter_bloc"]
    DI["GetIt DI + LocalAuth Lock (Q16)<br/>MobileScanner + Geolocator + SAF"]
    UI --> DI
  end

  subgraph Supabase["Supabase Cloud (PostgreSQL 17)"]
    Auth["Supabase Auth<br/>Email (Resend SMTP) + Google PKCE"]
    RPC["Manager RPCs<br/>SECURITY DEFINER + Company RLS"]
    Edge["Edge Functions (verify_jwt=false)<br/>prepare-punch · record-punch"]
    DB[("PostgreSQL 17 (001–033)<br/>26 Tables · 100% RLS<br/>employee_secrets · punches")]
    Cron["pg_cron (* * * * *)<br/>dawam-recover-due-work"]

    Auth --> RPC
    RPC --> DB
    Edge --> DB
    Cron --> DB
  end

  DI -- "JWT + HTTPS" --> Auth
  DI -- "Manager Operations" --> RPC
  DI -- "Employee Attendance / Recovery" --> Edge
```

### هيكل المجلدات حسب الميزة

```text
lib/
├── core/                  # الثيم Aurora Glass، التوطين (l10n)، التوجيه (go_router)، الحقن (get_it)، الشبكة وFailClosed
└── features/
    ├── alerts/            # مركز التنبيهات التشغيلية وحالة الحل
    ├── attendance/        # مسار الموظف، التحضير والتسجيل والاسترداد (T15)، QR، GPS، الإيصال وS03
    ├── auth/              # مصادقة المدير (Email/Google PKCE)، الاستعادة، وقفل الخلفية (Q16)
    ├── dashboard/         # لوحة المتابعة اليومية وملخص الحضور والانصراف
    ├── employees/         # إدارة الموظفين، PIN، النقل/الإنهاء/إعادة التوظيف، واستيراد CSV/Excel
    ├── organizations/     # الشركات والفروع والأقسام ونطاق التحقق (verification_radius_m) والتوافق
    ├── periods/           # إغلاق الشهر لكل فرع، قائمة الموانع، وإعادة الفتح الموثّقة
    ├── reports/           # التقارير اليدوية (يومي/حركات/ملخص) وتصدير CSV الآمن
    ├── reviews/           # مراجعة النواقص، قرارات التأخير، والتصحيحات اليدوية بتوقيت القاهرة
    ├── schedules/         # الجداول الأسبوعية، الورديات الليلية، الإجازات، العطلات، الإعفاءات والمأموريات
    ├── sessions/          # جلسات الحضور لكل فرع، رموز QR وتدويرها، وتفعيل/تعطيل QR وGPS
    └── settings/          # تفضيلات اللغة (AR/EN)، حالة الجلسة، والخروج الآمن
supabase/
├── migrations/            # الإنتاج `001`–`033` · المرشح المحلي غير المدموج حتى `041`
├── functions/             # prepare-punch و record-punch واختبارات العقد والخصوصية
└── tests/                 # 32 ملف pgTAP على المرشح المحلي (551 اختبارًا) · الإنتاج الموثّق سابقًا 28/504
site/                      # الموقع العام الثابت وسياسة الخصوصية (Cloudflare Pages: dawam-site)
```

---

## استنساخ الفريق ومتابعة التطوير

يمكن لأي عضو في الفريق استنساخ الفرع `main` والبدء مباشرة:

```powershell
git clone --branch main https://github.com/MinaRomanyBoles/Dawam.git
cd Dawam
```

بعد الاستنساخ اتبع قسم التشغيل المحلي أدناه. انسخ `.env.example` إلى ملف `.env` غير متتبَّع واملأه بقيم العميل العامة المحلية فقط. لا تضع مفاتيح الخدمة أو مواد التوقيع أو ملفات البيئة الحقيقية في Git.

حزمة الإنتاج الموقّعة `1.0.0+3` موجودة حاليًا كمسودة إصدار خاصة وليست تنزيلًا عامًا. لا تعتمد صفحة الإصدارات كرابط تحميل عام قبل نشر المسودة.

## التشغيل المحلي والاختبار والبناء

### المتطلبات المسبقة
- **Flutter `3.44.4`** / **Dart `3.12.2`** و**Java 17** و**Android SDK (`minSdk 24`, `targetSdk 36`)**
- **Node.js `24+`** و**Docker** و**Supabase CLI** للتطوير المحلي واختبارات pgTAP وEdge Functions

### 1. الإعداد وتوليد الكود وتشغيل Supabase المحلي

```powershell
flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
npx supabase start
```

> لا تضع أي مفاتيح خدمة أو أسرار OAuth أو كلمات مرور في Git. استخدم ملف `.env` محلي (مُتجاهَل في `.gitignore`) أو ملف JSON خارجي عبر `--dart-define-from-file` بالقيم العامة للعميل فقط:
>
> ```json
> {
>   "SUPABASE_URL": "http://127.0.0.1:54321",
>   "SUPABASE_ANON_KEY": "<local-or-publishable-anon-key>",
>   "GOOGLE_AUTH_ENABLED": false
> }
> ```
>
> عند التشغيل على جهاز Android أو محاكي مقابل Supabase المحلي، وجّه المنفذ عبر:
> `adb reverse tcp:54321 tcp:54321`

### 2. أوامر التحقق والاختبار (المطابقة لـ GitHub Actions CI)

| الفحص | الأمر | النتيجة المتحقّقة |
|---|---|---|
| التنسيق | `dart format --output=none --set-exit-if-changed lib test integration_test` | 0 فروق (`178` ملفًا) |
| التحليل الساكن | `flutter analyze` | `No issues found` |
| اختبارات Flutter | `flutter test` | **254/254 PASS** على مرشح الفرع غير المدموج |
| اختبارات Edge Functions | `node --test supabase/functions/punch_receipt.test.ts` | **8/8 PASS** |
| اختبارات قاعدة البيانات (pgTAP) | `npx supabase test db` | **32 ملفًا · 551/551 PASS** على المرشح المحلي |
| إعادة بناء وترقية الترحيلات (`001..041` و`030/031/032/033 → latest`) | `bash scripts/verify_migrations_upgrade.sh` | **5 قواعد معزولة PASS** · السحابة ما زالت `001`–`033` |

### 3. بناء الإصدار الموقّع (Release APK)

التوقيع التجريبي معطّل عمدًا في `android/app/build.gradle.kts`، لذا يفشل `flutter build apk --release` بوضوح ما لم تتوفر بيانات التوقيع خارج Git (`android/key.properties` وفق القالب [android/key.properties.example](android/key.properties.example) أو متغيرات `DAWAM_KEYSTORE_*`).

```powershell
flutter build apk --release --dart-define-from-file="<path-outside-git>\dawam-prod-client.json"
```

### 4. استكشاف أخطاء شائعة
- **فشل بناء Release برسالة `Dawam release signing is not configured`**: أنشئ `android/key.properties` خارج Git من المثال المتوفر؛ لن يسقط البناء أبدًا لتوقيع Debug.
- **عدم وصول المحاكي أو الهاتف إلى Supabase المحلي**: تأكد من تشغيل `adb reverse tcp:54321 tcp:54321` وتأكد من إزالته (`adb reverse --remove-all`) قبل اختبار الحزمة السحابية الإنتاجية.
- **رسالة `backend_upgrade_required` عند حفظ فرع**: تأكد من تطبيق الترحيلات `031` → `032` → `033` قبل تشغيل إصدار العميل الحديث. مرشح البنود 01–17 يحتاج أيضًا الترحيلات الأمامية `034`–`041` بعد دمج مصرّح؛ لا تُطبَّق على السحابة في هذا الطلب.

---

## دليل الوثائق الكامل

| القسم | الروابط |
|---|---|
| المنتج والمتطلبات | [وثيقة المتطلبات SRS](docs/01-Product/SRS.md) · [سجل القرارات](docs/01-Product/Decisions.md) · [قواعد حساب الوقت](docs/01-Product/Time-Rules.md) |
| البنية والبيانات | [بنية النظام](docs/02-Architecture/System-Architecture.md) · [المجلدات](docs/02-Architecture/Folder-Structure.md) · [عقود الاتصال](docs/02-Architecture/Contracts.md) · [قاموس الجداول](docs/03-Database/Database-Design.md) · [ERD](docs/03-Database/ERD.md) · [الصلاحيات وRLS](docs/03-Database/Access.md) · [مخططات UML](docs/04-UML/UML.md) |
| التصميم والتسليم | [خريطة الشاشات](docs/05-Design/Screen-Map.md) · [نظام Aurora Glass](docs/05-Design/Aurora-Glass.md) · [مصفوفة القبول (36 حالة)](docs/06-Delivery/Acceptance.md) · [نتائج التحقق الفعلية](docs/local/verification.md) · [الجاهزية](docs/06-Delivery/Readiness.md) · [المهام المتبقية](TODO.md) |
| التشغيل والخصوصية | [النشر والترحيل والرجوع](docs/operations/deployment-and-rollback.md) · [المصادقة وGoogle OAuth وSMTP](docs/operations/auth-smtp-google.md) · [الخصوصية والصلاحيات والدعم](docs/operations/privacy-and-support.md) · [الموقع العام](https://dawam.minaromany.online/) · [سياسة الخصوصية العامة](https://dawam.minaromany.online/privacy) |
| أدلة الاستخدام | [دليل المدير (عربي)](docs/guides/manager-guide-ar.md) · [Manager Guide (EN)](docs/guides/manager-guide-en.md) · [دليل الموظف (عربي)](docs/guides/employee-guide-ar.md) · [Employee Guide (EN)](docs/guides/employee-guide-en.md) |
| التشغيل المحلي | [إعداد Supabase المحلي](docs/local/supabase.md) · [إعداد Google Auth المحلي](docs/local/google-auth.md) |

---

> **التواصل والدعم**: لأي استفسارات فنية أو طلبات خصوصية متعلقة بحساب المدير، يرجى التواصل عبر البريد الرسمي `minaromanyofficial@gmail.com`. لم يُضف ملف ترخيص مفتوح المصدر في هذا المستودع بعد؛ تُحتفظ الحقوق لصاحب المستودع ما لم يُضف ترخيص صريح لاحقًا.
