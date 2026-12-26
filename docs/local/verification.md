# نتائج التحقق · مرشح الإصدار على الفرع `feat/dawam-phases-3-5`

التاريخ: 26 ديسمبر 2026. الفرع: `feat/dawam-phases-3-5`. لم يُطلب اعتماد بصري. المثيل العامل لقاعدة البيانات المحلية لم يُعد ضبطه. آخر ترحيل محلي: `202612240031_complete_punch_receipt.sql`. الترحيلات السحابية على مشروع Dawam (`kchpjxxrixxsbiaueojt`) عند `030` (`closed_month_guard`) بانتظار اجتياز بوابات المراجعة والدمج قبل الترقية الإنتاجية. الرقمان المعتمدان لـT34 بقيا كما هما دون إعادة حمل محلي: محلي **100/100 وp95 = 48ms**، سحابي **100/100 وp95 = 432ms ودفعة 20/20**.

## البيئة

| البند | النتيجة الفعلية |
|---|---|
| Flutter / Dart | 3.44.4 / 3.12.2 |
| Node.js | v24.11.1 (Windows) لاختبار دوال Edge مباشرة عبر `node --test` |
| الهوية والإصدار | `com.dawam.dawam` · `1.0.0+1` · `minSdk=24` · `targetSdk=36` |
| الهاتف الفعلي `phone-a` | غير ظاهر في `adb devices -l` ولا في أجهزة USB للنظام أثناء هذه الجولة (محجوب خارجيًا) |
| المحاكي | `dawam_api36` في `D:\dawam-avd` |
| Supabase المحلي (WSL) | يعمل بسلامة، آخر ترحيل `202612240031_complete_punch_receipt.sql`، ودالتا `prepare-punch` و`record-punch` محدّثتان |
| Dawam السحابي | `kchpjxxrixxsbiaueojt` (`eu-west-3`, `ACTIVE_HEALTHY`). مشروعا Uniform خارج النطاق تمامًا ولم يُمسّا |
| Google OAuth وSMTP | المزوّد السحابي لـGoogle غير مفعّل ولا توجد بيانات اعتماد Web OAuth أو SMTP خارجي مهيأة |

## نتائج الفحوص الآلية والاختبارات الحية

| الفحص | النتيجة الفعلية |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | خروج 0 (لا فروق) |
| `flutter analyze` | No issues found |
| `flutter test` (بدون dart-defines) | **142/142 PASS** |
| `node --test supabase/functions/punch_receipt.test.ts` | **4/4 PASS** (توحيد الإيصال وحقل `branch_name` في المسارات الأولية والمعادة والمستعادة) |
| `npx supabase test db` (pgTAP) | **26 ملفًا · 458 اختبارًا · PASS** |
| `bash scripts/verify_migrations_upgrade.sh` (قاعدتان معزولتان) | `CLEAN_REPLAY_OK migrations=31` و`UPGRADE_FROM_030_OK forward_migrations=1 backfilled_branch=Legacy Maadi` |
| `live_t14_s03_test.dart` (مع `.env` و`dawam-acc-live.env`) | **6/6 PASS** |
| `live_t15_drop_test.dart` (مع التحقق من `branch_name` في الإيصال المستعاد) | **6/6 PASS** |
| `live_m07_t19_t20_test.dart` | **2/2 PASS** |
| `run_local_email.mjs` (Mailpit تسجيل + تأكيد + استعادة + رفض كلمة المرور القديمة) | **PASS** |
| `run_t02_delayed_switch.mjs` | **PASS** |
| `run_t12_concurrent.mjs` | **PASS** (حركة واحدة مقبولة + الثانية `cooldown`) |
| `run_t15_rpc_drop_edge.mjs` و`run_csv_owner.mjs` و`run_t31_job_gap.mjs` | **PASS** |
| `run_t35_restore.mjs` (نسخ احتياطي مشفّر واستعادة معزولة + دخول GoTrue) | **PASS** محليًا (8.9 ثوانٍ؛ النسخ المجدول السحابي الخارجي ما زال محجوبًا بغياب مخزن خاص) |
| `flutter build apk --release` بدون بيانات توقيع | **يفشل بوضوح (`exit 1`)** مع تعطيل التوقيع التجريبي |
| `flutter build apk --debug --dart-define-from-file=.env` | **PASS** (`app-debug.apk` بالأيقونة التكيفية وشاشة البداية والـ Manifest المحصّن) |

## إصلاحات النتائج A–E وT16 وT28

- **A (روابط الفرع الخارجية)**: `dawam://branch?token=...` يُحدّد رمز الفرع فقط عبر `PunchBranchLinkSelected` داخل شاشة `/punch` مع تفريغ حقول الموظف والتحدي السابقين، دون إرسال تلقائي أو كسر استعادة `unknown_outcome`.
- **B (اكتمال الإيصال و`branch_name`)**: الترحيل الأمامي `202612240031_complete_punch_receipt.sql` أضاف `public.punches.branch_name` و`private.build_punch_receipt(...)`، وحفظ اسم الفرع تاريخيًا عند الإدراج (مع معالجة تعارض اسم المتغير `attempt_id` في مسار الإعادة)، ووحدت دوال `prepare-punch` و`record-punch` و`SupabasePunchRepository` الإيصال كاملًا.
- **C (إغلاق وإعادة فتح الشهر)**: `reopen` يرتبط صراحة بـ`closureId` و`expectedRevision` المعروضين ويرفض النسخة المتقادمة برسالة محلية مع إعادة تحميل؛ وشاشة مراجعة الإغلاق لم تعد تحوّل `close_blocked` إلى رسالة «الشهر مغلق مسبقًا» بل تعرض الموانع الموطّنة بوضوح.
- **D (قفل المدير الفوري Q16)**: أُزيل تجاوز القفل عند فتح منتقي الملفات؛ أي خلفية (`paused`/`hidden`) تقفل الجلسة فورًا خلف حاجز `ManagerLockPage` المعتم وتستأنف بعد فتح القفل أو تتجاهل النتيجة عند اختيار إعادة تسجيل الدخول.
- **E (أمان الاستيراد والتصدير) + T16 + T28**: مسح المعاينة فور اختيار ملف جديد وربط المعاينات بالشركة ومعالجة BOM/CRLF والملفات التالفة؛ مسح رسالة التصدير السابقة ومعالجة أخطاء الحفظ دون نجاح مضلل؛ إضافة `save_exception` وباقي الدوال لمصفوفة `anon` في `pr1_device_anon_rpc_test.sql`؛ ومنع سباق تبديل نوع التقرير أثناء التحديث في `ReportsPage`.

## مصفوفة الصلاحيات المختصرة (T16)

| الدور | `employee_*_punch` (SQL) | RPCs الإدارية (`save_exception`, `close_month`, `export_csv`, `refresh_report`, `amend_punch`, إلخ) | قراءة الجداول المباشرة / `employee_secrets` |
|---|---|---|---|
| `anon` | ممنوع (`REVOKE`) | ممنوع (`REVOKE` في 027 + مُثبت في `pr1_device_anon_rpc_test.sql`) | ممنوع (RLS + منح مقيدة) |
| `authenticated` (مدير موثق) | ممنوع (`REVOKE`) | مسموح مع فحص ملكية الشركة `private.require_owner(p_company_id)` داخل كل RPC | مقيد بشركته عبر RLS؛ `employee_secrets` بلا سياسات (ممنوع كليًا) |
| `service_role` (Edge Functions فقط) | مسموح (`GRANT EXECUTE`) | مسموح تشغيليًا من الخادم فقط | وصول خادمي محصور ببيئة الدوال الطرفية |

## العوائق الخارجية المتبقية قبل الدمج والإصدار

1. توصيل الهاتف الفعلي `phone-a` لإكمال الأدلة الفعلية لـ `T01` (كاميرا QR) و`T09` و`T12`/`T13` (GPS والسباق مع AVD) و`T26` (جلستا تطبيق حقيقيتان).
2. توفير بيانات اعتماد Google Web OAuth وخدمة SMTP مصرحة لمشروع Dawam السحابي لإكمال `T03` السحابي.
3. توفير مخزن كائنات خاص ومفتاح تشفير منفصل لتفعيل `.github/workflows/scheduled-backup.yml` وتنفيذ استعادة من نسخة مجدولة فعلية لإغلاق `T35`.
4. إعداد `keystore` إصدار خارج Git في حفظ آمن تحت إشراف المالك لإنتاج `app-release.apk` الموقّع واختباره منفصلًا عن USB.
