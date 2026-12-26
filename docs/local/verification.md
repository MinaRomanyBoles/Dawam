# نتائج التحقق · مرشح الإصدار على الفرع `feat/dawam-phases-3-5`

التاريخ: 26 ديسمبر 2026. الفرع: `feat/dawam-phases-3-5`. لم يُطلب اعتماد بصري ولم تُنشأ حسابات تجريبية. المثيل العامل لقاعدة البيانات المحلية لم يُعد ضبطه. آخر ترحيل محلي: `202612240033_branch_radius_version_guard.sql`. تم دمج التزام إزالة النسخ الاحتياطي الخارجي المخصص (`798ef745ada2748e7ada8ffaece577c514f2c6dd`) بحيث يقتصر `T35` على خصوصية سجلات رصد الأعطال (`Q47`) مع الإبقاء على النسخ الاحتياطي المدار عبر Supabase واسترداد مفتاح التوقيع ومنطق استرداد التطبيق وسلامة الترحيلات. الترحيلات السحابية على مشروع Dawam (`kchpjxxrixxsbiaueojt`) عند `030` (`closed_month_guard`) بانتظار استكمال بوابات المراجعة والدمج قبل الترقية الإنتاجية (`031` → `032` → `033`). الرقمان المعتمدان لـ `T34`: محلي **100/100 وp95 = 48ms**، سحابي **100/100 وp95 = 432ms ودفعة 20/20**.

## البيئة

| البند | النتيجة الفعلية |
|---|---|
| Flutter / Dart | 3.44.4 / 3.12.2 |
| Node.js | v24.11.1 (Windows) لاختبار دوال Edge مباشرة عبر `node --test` |
| الهوية والإصدار | `com.dawam.dawam` · `1.0.0+2` (مرشح ما قبل الترقية؛ إصدار الإنتاج الموقّع يستخدم `versionCode >= 3` من `main` المعتمد) · `minSdk=24` · `targetSdk=36` |
| الهاتف الفعلي `phone-a` | `SM-A566B` (`Android 17`) متصل ومفوّض عبر USB (`adb reverse tcp:54321 tcp:54321`) — نُفّذ عليه `integration_test/physical_device_acceptance_test.dart` بالكامل؛ شاشة القفل (`isKeyguardShowing=true`) أوقفت إطارات Choreographer لاختبارات الواجهة المصوّرة فاستُكملت الواجهة المصوّرة على `dawam_api36` |
| المحاكي | `dawam_api36` (`Android 16`, `D:\dawam-avd`) — نُفّذت عليه اختبارات التكامل الثلاثة (`app_smoke_test.dart`، `branch_link_camera_test.dart`، `physical_device_acceptance_test.dart`) بنجاح كامل |
| Supabase المحلي (WSL) | يعمل بسلامة، آخر ترحيل `202612240033_branch_radius_version_guard.sql`، ودالتا `prepare-punch` و`record-punch` حيّتان |
| Dawam السحابي | `kchpjxxrixxsbiaueojt` (`eu-west-3`, `ACTIVE_HEALTHY`, PG 17.12). مشروعا Uniform خارج النطاق تمامًا ولم يُمسّا |
| فحص صلاحيات المصادقة | `Supabase`: وصول MCP لمشروع Dawam فقط مع قراءة GoTrue العامة (`email=true`, `google=false`) وغياب Management API لتعديل Auth؛ `Google Cloud`: مفقود (`MISSING`)؛ `SMTP`: مفقود (`MISSING` — AWS SES/Route53 أعادا `AccessDeniedException` ولا نطاقات في Vercel) |

## نتائج الفحوص الآلية واختبارات الجهاز الحقيقي

| الفحص | النتيجة الفعلية |
|---|---|
| `flutter gen-l10n` + `build_runner` + `dart format --output=none --set-exit-if-changed lib test integration_test` | خروج 0 (لا فروق) |
| `flutter analyze` | No issues found |
| `flutter test` | **162/162 PASS** (يشمل `branch_compatibility_and_loading_test.dart` و`branch_verification_radius_test.dart` و`monitoring_privacy_t35_test.dart`) |
| `node --test supabase/functions/punch_receipt.test.ts` | **8/8 PASS** (توحيد الإيصال و`branch_name` و`allowed_radius_m` و`policy_changed` واختبار خصوصية السجلات `T35/Q47`) |
| `npx supabase test db` (pgTAP) | **28 ملفًا · 504 اختبارات · PASS** (يشمل `branch_verification_radius_test.sql` و`branch_radius_version_guard_test.sql`) |
| `bash scripts/verify_migrations_upgrade.sh` (4 قواعد معزولة) | `CLEAN_REPLAY_OK migrations=33` و`UPGRADE_FROM_030_OK` (`42703` مؤكد + ترقية `031..033`) و`UPGRADE_FROM_031_OK` (`42703` مؤكد + ترقية `032..033`) و`UPGRADE_FROM_032_OK` (`version_required` + حفظ التحديثات القديمة) |
| `integration_test/physical_device_acceptance_test.dart` على **`phone-a` (`SM-A566B`, Android 17)** | **PASS** (تخصيص النطاق وحفظه وإعادة الجلب الباردة وحارس `033` `version_required`/`version_conflict` + `T09` تدوير QR ورفض الرمز القديم والفرع الخطأ + `T13`/`T14` قراءة ~40م ترفض عند 25م وتقبل عند 100م دخولًا وخروجًا مع `policy_changed` وتعطيل GPS وإيصال `branch_name` + سباق `T12` بعميلين مستقلين + سباق `T26` بعميلين مستقلين + قفل المدير `Q16`؛ `CLEANUP_REMAINING_USERS=0`) |
| `app_smoke_test.dart` + `branch_link_camera_test.dart` + `physical_device_acceptance_test.dart` على **`dawam_api36` (`Android 16`)** | **4/4 PASS** (مسار الموظف البارد والدافئ، تحليل الروابط دون تسجيل تلقائي، وكامل مصفوفة `033` وT09/T12/T13/T14/T26/Q16) |
| اختبارات القبول الحية السابقة (`live_t14_s03`, `live_t15_drop`, `live_m07_t19_t20`, `run_local_email`, `run_t02_delayed_switch`, `run_t12_concurrent`, `run_t15_rpc_drop_edge`, `run_csv_owner`, `run_t31_job_gap`) | **PASS** محليًا (مع إزالة `run_t35_restore.mjs` وسكربتات النسخ الاحتياطي المخصصة بموجب `798ef745`) |
| `flutter build apk --release` بدون بيانات توقيع | **يفشل بوضوح (`exit 1`)** مع تعطيل التوقيع التجريبي |

## إصلاحات مراجعة `6c3601f` (المخاطران 1 و2 + T35/Q47)

- **المخاطر 1 (التوافق ضد `030`/`031` مقابل `032`/`033`)**: `SupabaseOrganizationRepository` يفحص وجود `branches.verification_radius_m` قبل أي تعديل في `createCompany` (لمنع إنشاء شركة يتيمة) و`saveBranch`، ويرفض أي استجابة `manage_organization` تخلو من `verification_radius_m` أو تخالف القيمة المطلوبة بدل تعويضها بقيمة الطلب، مع رسالة موطّنة (`backendUpgradeRequired`).
- **المخاطر 2 (تحميل `EditBranchPage` والقفل التفاؤلي `033`)**: تعطيل الحقول وزر الحفظ وإعادة التعيين حتى يكتمل تحميل الفرع ونسخته `version` بنجاح، تصفير الحقول وتجاهل الاستجابات المتقادمة عند تبديل `branchId`/`companyId`، زر إعادة المحاولة عند الفشل أو غياب الفرع، والترحيل الأمامي الجديد `202612240033_branch_radius_version_guard.sql` الذي يفرض `version_required` عند تعديل `verification_radius_m` دون `p_expected_version` مع الإبقاء على التحديثات القديمة التي لا ترسل النطاق.
- **خصوصية سجلات الأعطال (`T35 / Q47`)**: لا توجد أي نداءات `print`/`debugPrint` في `lib/`، وطبقة `FailClosed` تخفي تفاصيل أخطاء الشبكة الخام خلف `unknown_outcome`، وسجلات دوال Edge تسجّل رموزًا ثابتة وحالة HTTP فقط بلا أي PIN أو بريد أو رمز QR أو إحداثيات (`monitoring_privacy_t35_test.dart` + `punch_receipt.test.ts`).

## العوائق الخارجية المتبقية قبل الدمج والترقية الإنتاجية

1. **مسح الكاميرا الحي (`T01`) وGPS الميداني الخارجي (`T13`) على شاشة `phone-a` المفتوحة**: اختُبر التوجيه وتحليل الروابط والقراءات المحددة برمجيًا على `phone-a` و`dawam_api36`، لكن مسح رمز QR مطبوع/معروض بكاميرا الهاتف الحقيقية وتجربة GPS الميدانية في الهواء الطلق يتطلبان تشغيلًا يدويًا من المالك على شاشة الهاتف المفتوحة.
2. **ضبط Google Web OAuth وخدمة SMTP المخصصة على Dawam السحابي (`T03`)**: يتطلب تنفيذ المالك في Google Cloud Console ومزوّد SMTP ولوحة تحكم Supabase (`kchpjxxrixxsbiaueojt`) وفق جدول فحص الصلاحيات.
3. **المراجعة المستقلة واعتماد طلب الدمج PR #1 (`T36`)**: قبل الدمج وترقية السحابة (`031` → `032` → `033`) ونشر دوال Edge وبناء APK الإنتاج النهائي (`versionCode >= 3`).
