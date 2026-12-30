# نتائج التحقق الفعلية · الإصدار الإنتاجي `1.0.0+3` وإطلاق الموقع وOAuth

## مرشح محلي غير مدموج · بنود المراجعة 01–17 · 30 ديسمبر 2026

هذه الجولة لا تستبدل الجدول التاريخي أدناه. المصدر الإنتاجي يبقى `fcb413e`. مصدر مسودة `v1.0.0` هو `1e8d8c3`. رأس `main` عند التدقيق هو `e5c20c5`. الرأس الحالي لـ `main` بعد دمج قالب بلاغ العطل هو `c08a820`. العمل الحالي غير مدموج على `feat/audit-01-05-correctness`. الترحيلات المحلية `034`–`042` غير مطبّقة على السحابة.

| الفحص | النتيجة |
|---|---|
| `flutter gen-l10n` و`dart run build_runner build` | اكتمل؛ الملفات المولَّدة للترجمة متجاهلة في Git |
| `dart format --output=none --set-exit-if-changed lib test integration_test` | PASS · 178 ملفًا |
| `flutter analyze` | PASS |
| `flutter test` الافتراضي | 256/256 PASS بما يشمل نطاق الجدول وPIN الاستيراد وتغطية الشاشات الأربعين مع إثبات الصفحة المعروضة وحالات التحميل والفراغ والانقطاع والنتيجة المجهولة؛ اختبارات القبول الحية تتخطى بصمت إذا لم تُضبط `127.0.0.1`، وهذا التخطي ليس نجاحًا |
| T14 / T15 / T19 / T20 الحية المضبوطة | PASS بعد إعادة تجهيز fixtures ودون طباعة الأسرار: T14 6/6 · T15 6/6 · T19/T20 2/2 |
| `node test/acceptance/run_t15_rpc_drop_edge.mjs` | PASS: 503 ثم نفس الإيصال والوقت وصف واحد |
| Edge | 8/8 PASS |
| pgTAP | 32 ملفًا · 554/554 PASS بما يشمل `audit_schedule_scope_test.sql` |
| ترحيلات معزولة | CLEAN_REPLAY_OK migrations=42؛ ترقيات 030/031/032/033 إلى الأحدث ناجحة |
| محاكي `dawam_smoke_api36` | smoke 1/1 وbranch_link 2/2 PASS بعد تشغيل كل ملف على حدة. `physical_device_acceptance_test.dart` تخطى علنًا: `Device acceptance fixture is incomplete` و`T26 not executed` |
| هاتف `SM A566B` | غير متصل في هذه الجولة. لم يُزل التطبيق الإنتاجي |

الحالات اليدوية T01/T09 وT03 وT12/T26 وT36 تبقى PARTIAL إلى أن تتوفر كاميرا حية وحساب Google ثانٍ وهاتفان ومراجعة GitHub مستقلة.

## السجل التاريخي

التاريخ: 29 ديسمبر 2026 · الالتزام الإنتاجي لتطبيق Android على `main`: `fcb413e515e3ff9dd23eb4cee7c071c93a510dfb` (`1.0.0+3`) · فرع متابعة مراجعة ما بعد PR #2: `fix/pr2-post-merge-followup`.
لم يُعد ضبط قاعدة البيانات المحلية العاملة، ولم تُمسّ قواعد أو خدمات مشروعَي Uniform أو الموقع الشخصي القائم (`minaromany.online`). مسودة GitHub Release `v1.0.0` ما زالت Draft وغير منشورة.

> **فصل خطوط الأساس التاريخية عن الحالة الحالية**: شملت الجولات السابقة مرشّحَي ما قبل القطع (`1.0.0+1` و`1.0.0+2` على PR #1). تم دمج PR #1 في `main` (`fcb413e`)، وتنفيذ القطع الإنتاجي على Dawam Cloud (`kchpjxxrixxsbiaueojt`) بالترحيلات `001`–`033` ودالتَي Edge `v2`، وبناء الحزمة الإنتاجية الموقّعة `1.0.0+3`، ثم إطلاق الموقع العام وسياسة الخصوصية على `https://dawam.minaromany.online/` ونقل Google OAuth (`dawam-518916`) إلى وضع الإنتاج مع توثيق ونشر Branding.

## 1. الحالة الحية للخدمات والبنية الإنتاجية (تم التحقق 2026-12-26)

| الخدمة | الحالة الفعلية المتحقّقة |
|---|---|
| حزمة الإنتاج الموقّعة (`1.0.0+3`) | `com.dawam.dawam` (`versionCode=3`, `minSdk=24`, `targetSdk=36`) من الالتزام `fcb413e` · SHA-256: `27cf35e31d2183ef0cf06d4658a4c67de5c99ed06a15bd592d794accf9bfa580` · شهادة التوقيع (`CN=Dawam Release, O=Dawam, C=EG`): `7c42f3202da0587c491307c498249fd4f4d9f478a91ad5eaeb4f29ed944bb893` |
| الموقع العام وسياسة الخصوصية (`Cloudflare Pages: dawam-site`) | `https://dawam.minaromany.online/` و`/privacy` (`HTTP 200`، ثنائي اللغة). بعد دمج هذه المتابعة يُعاد نشر `site/` ليظهر وضع الاختبار الخاص بدل ادّعاء تنزيل عام. `minaromany.online` و`www` لم يُمسّا في هذه الجولة |
| Google Auth Platform (`dawam-518916`) | **Audience**: `In production` (`User type: External`) · **Branding**: `Verified and published` (`Your branding has been verified and is being shown to users`، بعد توثيق ملكية `https://dawam.minaromany.online/` في Search Console عبر ملف HTML) · **Data Access**: `Verification is not required` (0 نطاقات حساسة أو مقيدة؛ `openid`, `email`, `profile` فقط) |
| Resend Custom SMTP (`dawam.minaromany.online`) | النطاق **`Verified`** (DKIM/SPF) · المرسِل `noreply@dawam.minaromany.online` عبر `smtp.resend.com:465` · جميع سجلات DNS الأصلية محفوظة |
| Dawam Cloud Supabase (`kchpjxxrixxsbiaueojt`) | PG 17.12 · الترحيلات `001`–`033` كاملة · `prepare-punch` و`record-punch` (`v2`, `ACTIVE`, `verify_jwt: false`) · **26/26** جدول عام بـ RLS (`0` بدون RLS) · **`0`** دوال RPC عامة متاحة لـ `anon` · **`0`** حركات مكررة · الحجم `75 MB` (`15.04%` من 500 MB) · `pg_cron` (`dawam-recover-due-work`, `* * * * *`) آخر 5 تشغيلات `succeeded` · ملاحظة خطة مجانية: `auth_leaked_password_protection` معطّلة على خطة Supabase المجانية |

## 2. نتائج الفحوص الآلية (أُعيد تشغيل المتاح منها في 2026-12-29)

| الفحص | النتيجة الفعلية |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test integration_test` | **PASS** (0 فروق · 160 ملفًا) في 2026-12-29 |
| `flutter analyze` | **PASS** (`No issues found`) في 2026-12-29 |
| `flutter test` | **PASS · 162/162** في 2026-12-29 |
| `node --test supabase/functions/punch_receipt.test.ts` | **PASS · 8/8** في 2026-12-29 |
| `npx supabase test db` (pgTAP) | آخر نجاح موثّق: **28 ملفًا · 504/504** في 2026-12-26. إعادة التشغيل في 2026-12-29 تعذّرت لأن Docker غير متاح على PATH وDocker daemon غير شغّال |
| `bash scripts/verify_migrations_upgrade.sh` | آخر نجاح موثّق: **4 قواعد معزولة** في 2026-12-26. لم يُعَد التشغيل في 2026-12-29 لنفس قيد Docker |
| فحص الموقع المحلي (`site/` على `http://127.0.0.1:4173`) | **PASS** في 2026-12-29: النص العربي/الإنجليزي يوضح الاختبار الخاص وعدم وجود تنزيل عام، وأزرار المعرض قابلة للتركيز، وEnter/Space يفتحان المعاينة، وEsc يغلقها ويعيد التركيز، وزر الإغلاق ظاهر |
| اختبار Google OAuth الحي على الحزمة الموقّعة `1.0.0+3` (`dawam_api36` ضد Dawam Cloud) | الدليل السابق في 2026-12-26 يبقى قائمًا لإطلاق Chrome PKCE والإلغاء. لم يُعَد في 2026-12-29 لعدم وجود محاكي/هاتف متصل |
| صحة Dawam Cloud (`kchpjxxrixxsbiaueojt`) | 2026-12-29 17:09–17:11 UTC: `26/26` جداول عامة بـ RLS، `0` دوال `anon`، `0` مجموعات حركات مكررة، الحجم `77 MB`، `prepare-punch` و`record-punch` `v2 ACTIVE`، و`dawam-recover-due-work` نشط وآخر 5 تشغيلات `succeeded`. هذا فحص صحة لاحق لنافذتَي T+1h وT+24h بعد إطلاق 2026-12-26، وليس سجل استخدام موظفين حي |

## 3. مصالحة مصفوفة القبول الكاملة (36 حالة: `T01`–`T36`)

الملخص الصريح: **30/36 `PASS` · 6/36 `PARTIAL` · 0 `FAIL` · 0 `BLOCKED` · 0 `NOT RUN`**.

| الحالة | النتيجة | المتوقع مقابل الملاحظ فعليًا | الالتزام/الإصدار | التاريخ | البيئة | الدليل المختصر | الفجوة المتبقية |
|---|---|---|---|---|---|---|---|
| **T01** | **PARTIAL** | فتح `dawam://branch` البارد والدافئ يفتح مسار الموظف دون حركة تلقائية أو كشف المدير، وبث الكاميرا `MobileScanner` يعمل على `phone-a` | `fcb413e` / `1.0.0+3` | 2026-12-26 | `phone-a` (`SM-A566B`) + `dawam_api36` | `branch_link_camera_test.dart` (2/2 PASS) + بث CameraX فعلي + فتح رابط بارد على APK الإنتاج | توجيه عدسة `phone-a` يدويًا لمسح رمز QR حي معروض على شاشة أخرى أثناء المراجعة اليدوية |
| **T02** | **PASS** | تبديل الشركة يلغي/يهمل الردود السابقة ويفصل النطاق دون استيراد SDK في طبقة المجال | `fcb413e` / `1.0.0+3` | 2026-12-26 | محلي + `flutter test` | `run_t02_delayed_switch` + اختبارات BLoC و`flutter analyze` | لا توجد |
| **T03** | **PARTIAL** | التسجيل وتأكيد البريد والاستعادة عبر Resend (`dawam://auth/recovery`) نجحت كاملة؛ Google OAuth نُقل إلى `In production` مع Branding موثّق ومنشور وإطلاق Chrome PKCE الموثّق والإلغاء النظيف وقفل `Q16` | `fcb413e` / `1.0.0+3` | 2026-12-26 | Dawam Cloud + `dawam_api36` + `phone-a` | تسليم Resend (`Delivered`)، `auth.identities`، شاشة Chrome `to continue to Dawam` + `Privacy Policy`، واختبار `Q16` | إتمام تسجيل دخول تفاعلي بحساب Google ثانٍ خارج قائمة الاختبار السابقة على الهاتف يدويًا |
| **T04** | **PASS** | رفض تكرار كود الموظف عالميًا بين الشركات وتحديد الفرع دون كشف قائمة عامة | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`constraints_test.sql`، `punch_rules_test.sql`) + `flutter test` | لا توجد |
| **T05** | **PASS** | إعادة ضبط PIN تولّد 6 خانات عشوائية وتبطل الدليل السابق دون تسجيل القيمة | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP + `flutter test` + `monitoring_privacy_t35_test.dart` | لا توجد |
| **T06** | **PASS** | معاينة CSV/Excel تعرض كل أخطاء الصفوف وتمنع الإدخال الجزئي وتفرض حد 100 موظف نشط | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP + `flutter test` | لا توجد |
| **T07** | **PASS** | منع النقل المؤرّخ مع حضور مفتوح، وبعد التسوية يحتفظ بالرمز والـ PIN والحركات التاريخية بفرعها | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`acceptance_remaining_test.sql`) | لا توجد |
| **T08** | **PASS** | إعادة التوظيف بعد فجوة تحافظ على نفس معرّف الموظف بتكليف جديد بلا غيابات خلال الفجوة | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`acceptance_remaining_test.sql`) | لا توجد |
| **T09** | **PARTIAL** | استمرار QR عبر الجلسات وإبطاله فور التدوير ورفض الفرع غير المطابق متحققة برمجيًا على الهاتف والمحاكي | `fcb413e` / `1.0.0+3` | 2026-12-26 | `phone-a` + `dawam_api36` + محلي | `physical_device_acceptance_test.dart` + pgTAP `acceptance_t09_t10_t11_test.sql` | مسح رمز QR المُدوَّر يدويًا بكاميرا `phone-a` بالتزامن مع `T01` |
| **T10** | **PASS** | انتهاء الخدمة أو الجلسة تلقائيًا يمنع `IN` ويسمح فقط بإكمال `OUT` المؤهل بعد التحقق | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`acceptance_t09_t10_t11_test.sql`، `pr1_recheck_test.sql`) | لا توجد |
| **T11** | **PASS** | الإيقاف اليدوي للجلسة يمنع كل الحركات حتى الاستئناف حتى مع وجود حضور مفتوح أو استثناءات | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`acceptance_t09_t10_t11_test.sql`) | لا توجد |
| **T12** | **PARTIAL** | رفض الحركة العكسية عند 04:59 وقبولها عند 05:00 ومهلة الفشل المنفصلة وسباق التزامن بعميلين مستقلين متحققة على `phone-a` و`dawam_api36` | `fcb413e` / `1.0.0+3` | 2026-12-26 | `phone-a` + `dawam_api36` + محلي | `physical_device_acceptance_test.dart` + `run_t12_concurrent` + pgTAP `acceptance_t12_t16_t23_t28_t31_test.sql` | شرط «هاتفان فعليان» حرفيًا غير مستوفى لتوفر هاتف فعلي واحد فقط (`phone-a` + محاكي `dawam_api36`) |
| **T13** | **PASS** | النطاق الافتراضي 50م والمخصص (`20/25/35/75/100/150/500م`)، حد `≤ R` مقابل `> R` قبل التقريب، الأرقام العربية/الإنجليزية، `policy_changed`، حارس `033`، وقراءة GPS فعلية من عتاد `phone-a` | `fcb413e` / `1.0.0+3` | 2026-12-26 | `phone-a` (عتاد GPS حقيقي) + `dawam_api36` + محلي | `REAL_HW_GPS_OK (accuracyM=20.0)` داخل 50م وخارج 25م + pgTAP `branch_verification_radius_test.sql` & `branch_radius_version_guard_test.sql` + `flutter test` | لا توجد |
| **T14** | **PASS** | رفض خارج النطاق يعرض `allowed_radius_m` الفعلي على S03 ويتجاهل قيمة العميل ويحفظ دليل الرفض تحت RLS دون كشف إحداثيات الفرع، ولا يلتقط عند تعطيل GPS | `fcb413e` / `1.0.0+3` | 2026-12-26 | `phone-a` + `dawam_api36` + محلي | `REAL_HW_GPS_OUT_OF_RANGE_PASS (allowedRadiusM=25)` + `punch_receipt.test.ts` + `flutter test` + pgTAP | لا توجد |
| **T15** | **PASS** | انقطاع الاتصال بعد الحفظ يعرض S05 ويسترجع الإيصال الواحد مع `branch_name` التاريخي دون تكرار الحركة ويمسح الحقول | `fcb413e` / `1.0.0+3` | 2026-12-26 | محلي + Edge + `flutter test` | `live_t15_drop` + `run_t15_rpc_drop_edge` + `punch_receipt.test.ts` + `unknown_outcome_page_test.dart` | لا توجد |
| **T16** | **PASS** | رفض مدير شركة أخرى و`anon` عن جميع الجداول والتقارير والـ RPCs | `fcb413e` / `1.0.0+3` | 2026-12-26 | Dawam Cloud + محلي | Cloud: `26/26` جداول بـ RLS و`0` دوال `anon` + pgTAP `rls_isolation_test.sql` & `pr1_device_anon_rpc_test.sql` | لا توجد |
| **T17** | **PASS** | أولوية الجدول (استثناء اليوم ← موظف ← فرع ← شركة) مع الحفاظ على التاريخ | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`pr1_premerge_schedule_scope_test.sql`، `time_rules_test.sql`) | لا توجد |
| **T18** | **PASS** | إجازة 7 أيام بينها عطلة و2 راحة تُصنّف 4 شخصية + 1 عطلة + 2 راحة | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`pr1_recheck_schedule_test.sql`) | لا توجد |
| **T19** | **PASS** | وردية 22:00 آخر الشهر حتى 06:00 التالي تُحسب 8 ساعات للشهر الأول وإغلاقه ينتظر نهايتها | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`acceptance_t19_t20_test.sql`) + `live_m07_t19_t20` | لا توجد |
| **T20** | **PASS** | التعامل الصحيح مع الأوقات المتكررة وغير الموجودة عند تغيير الساعة بتوقيت القاهرة وفروق UTC | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`acceptance_t19_t20_test.sql`، `correction_cairo_test.sql`) | لا توجد |
| **T21** | **PASS** | عدم الربط التلقائي عند حد 24 ساعة أو بدء الوردية التالية مع تنبيه بلا ساعات مختلقة | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`time_rules_test.sql`) | لا توجد |
| **T22** | **PASS** | حضور ثانٍ بعد المهلة يبقي الأول ناقصًا ويقرن الانصراف بالأحدث | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`punch_rules_test.sql`) | لا توجد |
| **T23** | **PASS** | تطابق الأمثلة الستة في مرجع الوقت مع دمج التداخل وعدم تعويض النقص بالإضافي | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`time_rules_test.sql`، `acceptance_t12_t16_t23_t28_t31_test.sql`) | لا توجد |
| **T24** | **PASS** | الحضور والخروج قبل الوردية ثم عودة متأخرة يطلب قرارًا يمنع الإغلاق؛ العودة بعد الدوام تبقي الانصراف المبكر | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`acceptance_t24_test.sql`) | لا توجد |
| **T25** | **PASS** | الإعفاء الكامل والمأمورية بلا حركة وحسم تعارض المأمورية مع يوم الراحة قبل الحفظ | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`acceptance_remaining_test.sql`) | لا توجد |
| **T26** | **PARTIAL** | التصحيح المتزامن لنفس الإصدار يقبل مرة واحدة ويحفظ الأصل والسبب والمنفّذ ويرفض النسخة المتقادمة بعميلين مستقلين على `phone-a` و`dawam_api36` | `fcb413e` / `1.0.0+3` | 2026-12-26 | `phone-a` + `dawam_api36` + محلي | الدليل السابق لعميلين على الهاتف والمحاكي + pgTAP `pr1_recheck_ops_test.sql`. اختبار `T26` أصبح حالة مستقلة ويتخطى بوضوح إذا كان `DAWAM_ACC_REVIEW_ID` فارغًا بدل النجاح الصامت | شرط الجهازين المنفصلين ما زال يعتمد على توفر الهاتف الفعلي مع المحاكي في الجلسة الحالية؛ عميلان داخل عملية واحدة لا يكفيان |
| **T27** | **PASS** | حضور خارج الوردية فقط (غياب ونقص + إضافي) والجدول المفقود (مراجعة بلا افتراض غياب) | `fcb413e` / `1.0.0+3` | 2026-12-26 | Supabase محلي | pgTAP (`pr1_premerge_missing_schedule_test.sql`، `time_rules_test.sql`) | لا توجد |
| **T28** | **PASS** | لا حساب عند فتح التقرير؛ بقاء آخر نسخة وتاريخها مع تنبيه قِدمها عند التعديل أو فشل التحديث | `fcb413e` / `1.0.0+3` | 2026-12-26 | محلي + `flutter test` | pgTAP (`acceptance_t12_t16_t23_t28_t31_test.sql`) + `flutter test` | لا توجد |
| **T29** | **PASS** | إغلاق الفرع السليم فقط وحظر الفرع الذي به خروج ناقص أو قرار تأخير معلق مع موانع موطّنة | `fcb413e` / `1.0.0+3` | 2026-12-26 | محلي + `flutter test` | pgTAP (`acceptance_t29_t30_test.sql`، `branch_close_test.sql`) + `flutter test` | لا توجد |
| **T30** | **PASS** | منع تعديل شهر مغلق ثم السماح بعد إعادة فتح النسخة المعروضة بسبب مع حفظ النسخة السابقة | `fcb413e` / `1.0.0+3` | 2026-12-26 | محلي + `flutter test` | pgTAP (`acceptance_t29_t30_test.sql`، `pr1_device_closed_reclose_test.sql`) + `flutter test` | لا توجد |
| **T31** | **PASS** | استدراك المهام الفائتة (`dawam-recover-due-work`) دون مضاعفة التنبيه أو تحديث التقارير تلقائيًا | `fcb413e` / `1.0.0+3` | 2026-12-26 | Dawam Cloud + محلي | Cloud `cron.job_run_details` (آخر 5 تشغيلات `succeeded`) + pgTAP `cron_recovery_test.sql` + `run_t31_job_gap` | لا توجد |
| **T32** | **PASS** | تصدير CSV UTF-8 يطابق الفلاتر والنسخة والعربية، وإلغاء اختيار الملف لا يعرض نجاحًا زائفًا | `fcb413e` / `1.0.0+3` | 2026-12-26 | محلي + `flutter test` | `run_csv_owner` + اختبارات `reports` | لا توجد |
| **T33** | **PASS** | حفظ لغة الجهاز/التغيير اليدوي بعد إعادة التشغيل واتجاه RTL/LTR وتكبير 200% دون اقتطاع | `fcb413e` / `1.0.0+3` | 2026-12-26 | `dawam_api36` + `flutter test` | `flutter test` + فحص 11 لقطة حقيقية باللغتين العربية والإنجليزية | لا توجد |
| **T34** | **PASS** | حمل 100 موظف أقل بكثير من 2000ms (محلي `100/100` `p95=48ms`، سحابي معزول `100/100` `p95=432ms`، دفعة `20/20`) ورفض 429 دون تجاوز أو ترقية تلقائية | `fcb413e` / `1.0.0+3` | 2026-12-26 | معزول + Dawam Cloud | `quota_bloc_test.dart` + قياسات T34 المعتمدة + Cloud DB `75 MB` (`15.04%`) | لا توجد |
| **T35** | **PASS** | سجلات الأعطال وEdge تصدر رموز أخطاء وتوقيتات فقط بلا بيانات شخصية أو PIN أو إحداثيات (`Q47`) | `fcb413e` / `1.0.0+3` | 2026-12-26 | محلي + Edge + `flutter test` | `monitoring_privacy_t35_test.dart` + `punch_receipt.test.ts` + صفر `print`/`debugPrint` في `lib/` | لا توجد |
| **T36** | **PARTIAL** | فرع ميزة ووثائق محدثة واختبارات خضراء ومراجعة Pull Request وفق `Q48` | `fix/pr2-post-merge-followup` | 2026-12-29 | GitHub PR #1 + PR #2 + المتابعة الحالية | `GET /pulls/1/reviews` و`GET /pulls/2/reviews` أعادا قائمتين فارغتين في 2026-12-29. مراجعة ما بعد الدمج المرفقة ليست موافقة GitHub ولا تُؤرَّخ بأثر رجعي | لا توجد مراجعة GitHub رسمية مستقلة مسجّلة؛ لا تُحتسب الموافقة الذاتية ولا ملاحظات ما بعد الدمج كاجتياز `T36` |
