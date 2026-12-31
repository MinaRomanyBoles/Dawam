<p align="center">
  <img src="docs/screenshots/dawam-icon.svg" alt="أيقونة تطبيق دوام" width="88" height="88" />
</p>

<h1 align="center">دوام (Dawam) · إدارة الحضور والانصراف للفرق متعددة الفروع</h1>

<p align="center">
  <strong>تطبيق Android ثنائي اللغة لتسجيل الحضور والانصراف ومتابعة وقت العمل، بواجهة عربية RTL وإنجليزية LTR، مبني باستخدام Flutter وSupabase.</strong>
</p>

<p align="center">
  <a href="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml">
    <img src="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml/badge.svg?branch=main" alt="حالة GitHub Actions CI" />
  </a>
  <img src="https://img.shields.io/badge/Android-1.0.0%2B3-4F46E5" alt="إصدار تطبيق Android 1.0.0+3" />
  <img src="https://img.shields.io/badge/Flutter-3.44.4-02569B" alt="Flutter 3.44.4" />
  <img src="https://img.shields.io/badge/Supabase-PostgreSQL%2017-3ECF8E" alt="Supabase PostgreSQL 17" />
</p>

<p align="center">
  <a href="README.en.md"><strong>Read in English</strong></a> ·
  <a href="https://dawam.minaromany.online/">الموقع العام</a> ·
  <a href="https://dawam.minaromany.online/privacy">سياسة الخصوصية</a> ·
  <a href="docs/guides/manager-guide-ar.md">دليل المدير</a> ·
  <a href="docs/guides/employee-guide-ar.md">دليل الموظف</a> ·
  <a href="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml">فحوص CI</a>
</p>

---

## فهرس سريع

- [ما هو دوام؟](#ما-هو-دوام)
- [معرض الشاشات](#معرض-الشاشات-من-التطبيق-الفعلي)
- [مسارا المدير والموظف](#مسارا-الاستخدام)
- [الوظائف والقواعد الأساسية](#الوظائف-والقواعد-الأساسية)
- [المعمارية وتنظيم المشروع](#المعمارية-وتنظيم-المشروع)
- [الخصوصية وحدود المنتج](#الخصوصية-وحدود-المنتج)
- [التشغيل المحلي](#التشغيل-المحلي)
- [الاختبارات والحالة الحالية](#الاختبارات-والحالة-الحالية)
- [حل المشكلات](#حل-المشكلات-الشائعة)
- [دليل الوثائق والمساهمة](#دليل-الوثائق-والمساهمة)

## ما هو دوام؟

**دوام** تطبيق Android متصل بالإنترنت لإدارة الحضور والانصراف وحساب وقت العمل. يجمع تطبيق واحد بين مسارين منفصلين:

- **المدير:** يدير الشركات والفروع والموظفين والجداول والجلسات والمراجعات والتقارير والإغلاق الشهري لكل فرع.
- **الموظف:** يسجل الحضور أو الانصراف باستخدام الرقم الوظيفي ورمز PIN، دون إنشاء حساب بريد إلكتروني أو فتح واجهة المدير.

يدعم التطبيق العربية والإنجليزية، ويستخدم توقيت القاهرة في عرض وإسناد أيام العمل، بينما يحفظ لحظات الأحداث بصيغة UTC ويجعل الخادم المرجع النهائي لقبول الحركة وحسابها.

| معلومة | الوضع الحالي |
|---|---|
| المنصة | Android فقط في الإصدار الأول |
| معرّف التطبيق | <code>com.dawam.dawam</code> |
| الإصدار الإنتاجي الموثق | <code>1.0.0+3</code> · <code>minSdk 24</code> · <code>targetSdk 36</code> |
| الواجهة | العربية RTL والإنجليزية LTR · Aurora Glass الفاتح |
| التقنيات الأساسية | Flutter · Dart · Supabase · PostgreSQL 17 |
| السعة المستهدفة | حتى 100 موظف نشط لكل شركة |
| الاتصال | مطلوب عند استخدام التطبيق وتسجيل الحركات |
| نطاق المنتج | الحضور والانصراف ووقت العمل؛ لا توجد رواتب أو حسابات مالية |

> **حالة التوزيع:** الحزمة الموقعة <code>1.0.0+3</code> موجودة ضمن مسودة GitHub Release غير منشورة. لا يوجد رابط تنزيل APK عام حاليًا؛ لا تعتبر صفحة الإصدارات رابط تثبيت متاحًا قبل نشر الإصدار رسميًا.

## معرض الشاشات من التطبيق الفعلي

الصور التالية لقطات من تطبيق Flutter على Android باستخدام بيانات اختبار اصطناعية. كل صورة مرتبطة بملفها الأصلي داخل المستودع، ويُذكر بجانبها اتجاه ولغة الشاشة كما ظهرت فعلًا. لم تُنشأ لقطات مترجمة بديلة.

### البداية وتسجيل دخول المدير

<p align="center">
  <a href="docs/screenshots/01-welcome-ar.png"><img src="docs/screenshots/01-welcome-ar.png" width="190" alt="شاشة الترحيب في دوام باللغة العربية RTL" /></a>
  <a href="docs/screenshots/02-manager-sign-in-en.png"><img src="docs/screenshots/02-manager-sign-in-en.png" width="190" alt="شاشة تسجيل دخول المدير باللغة الإنجليزية LTR" /></a>
</p>

- **01 · الترحيب — عربي RTL:** اختيار تسجيل حركة أو مسح QR أو دخول المدير.
- **02 · دخول المدير — English LTR:** البريد وكلمة المرور وخيار Google وإنشاء حساب المدير.

### إدارة الشركة والفرع والموظفين

<p align="center">
  <a href="docs/screenshots/03-dashboard-ar.png"><img src="docs/screenshots/03-dashboard-ar.png" width="180" alt="لوحة متابعة المدير باللغة العربية RTL" /></a>
  <a href="docs/screenshots/04-branch-radius-ar.png"><img src="docs/screenshots/04-branch-radius-ar.png" width="180" alt="إعدادات الفرع ونطاق GPS باللغة العربية RTL" /></a>
  <a href="docs/screenshots/05-employees-en.png"><img src="docs/screenshots/05-employees-en.png" width="180" alt="قائمة الموظفين باللغة الإنجليزية LTR" /></a>
</p>

- **03 · لوحة المدير — عربي RTL:** أعداد الحاضرين والغائبين والناقصين والتنبيهات والحركات الأخيرة.
- **04 · إعدادات الفرع — عربي RTL:** إدخال الإحداثيات وضبط نطاق التحقق بالمتر وإعادته إلى 50 مترًا.
- **05 · الموظفون — English LTR:** البحث في دليل الموظفين وإجراءات الإضافة والاستيراد.

### جلسة الفرع وتسجيل الحركة والإيصال

<p align="center">
  <a href="docs/screenshots/06-branch-session-ar.png"><img src="docs/screenshots/06-branch-session-ar.png" width="180" alt="إعداد جلسة الفرع باللغة العربية RTL" /></a>
  <a href="docs/screenshots/07-employee-punch-ar.png"><img src="docs/screenshots/07-employee-punch-ar.png" width="180" alt="نموذج تسجيل الحضور والانصراف للموظف باللغة العربية RTL" /></a>
  <a href="docs/screenshots/08-punch-receipt-ar.png"><img src="docs/screenshots/08-punch-receipt-ar.png" width="180" alt="إيصال حركة حضور مؤكدة باللغة العربية RTL" /></a>
</p>

- **06 · جلسة الفرع — عربي RTL:** تشغيل الجلسة وخيارات QR وGPS.
- **07 · تسجيل الحركة — عربي RTL:** اختيار حضور أو انصراف وإدخال الرقم الوظيفي وPIN.
- **08 · الإيصال — عربي RTL:** تأكيد الحركة ووقت الخادم واسم الفرع.

### الاستثناءات والتقارير والإغلاق الشهري

<p align="center">
  <a href="docs/screenshots/09-outside-range-en.png"><img src="docs/screenshots/09-outside-range-en.png" width="180" alt="رسالة رفض التسجيل خارج نطاق الفرع باللغة الإنجليزية LTR" /></a>
  <a href="docs/screenshots/10-reports-ar.png"><img src="docs/screenshots/10-reports-ar.png" width="180" alt="نتائج تقارير الحضور باللغة العربية RTL" /></a>
  <a href="docs/screenshots/11-month-closure-en.png"><img src="docs/screenshots/11-month-closure-en.png" width="180" alt="شاشة إغلاق شهر الفرع باللغة الإنجليزية LTR" /></a>
</p>

- **09 · خارج نطاق الفرع — English LTR:** توضيح المسافة المقاسة ونطاق الفرع المسموح دون إظهار إحداثيات الفرع.
- **10 · التقارير — عربي RTL:** ملخص وقت العمل والتأخير والانقطاع والإضافي وتصدير CSV.
- **11 · إغلاق الشهر — English LTR:** الشهر المختار وموانع الإغلاق التي تحتاج إلى معالجة.

## مسارا الاستخدام

### مسار المدير

1. يسجل المدير ببريد إلكتروني مؤكد، أو عبر Google عندما يكون المزوّد مفعّلًا. يستطيع الحساب إدارة أكثر من شركة مع عزل بيانات كل شركة.
2. ينشئ الشركة ويضيف الفروع والأقسام الاختيارية، ويحدد إحداثيات الفرع ونطاق التحقق الخاص به.
3. يضيف الموظفين أو يستورد ملف CSV/Excel بعد معاينة الأخطاء والتكرارات. لا تُحفظ دفعة جزئية.
4. يضبط جداول العمل والورديات والاستثناءات المؤرخة مثل الإجازات والعطلات والإعفاءات والمأموريات.
5. يشغّل جلسة الفرع، ويحدد ما إذا كانت الحركة تتطلب QR أو GPS أو كليهما، ويشارك رمز الفرع عند الحاجة.
6. يراجع التنبيهات والحركات الناقصة، ويصحح السجلات بسبب موثق عند الحاجة.
7. يحدّث التقرير صراحةً، ويصدر CSV، ثم يغلق شهر كل فرع بعد إنهاء الموانع.

يغلق التطبيق واجهة المدير فور انتقال التطبيق إلى الخلفية، بما في ذلك فتح منتقي ملفات Android. يستأنف المدير العمل عبر قفل الجهاز المدعوم أو إعادة المصادقة.

### مسار الموظف

1. يفتح الموظف شاشة **تسجيل الحضور والانصراف**، أو رابط الفرع المرسل إليه؛ الرابط يحدد الفرع ولا ينفذ حركة تلقائيًا.
2. يختار **حضور (IN)** أو **انصراف (OUT)**، ثم يدخل الرقم الوظيفي ورمز PIN المكوّن من ست خانات.
3. يمسح رمز QR إذا كانت جلسة الفرع تشترطه.
4. يسمح بقراءة GPS أمامية واحدة عند طلبها وفق سياسة الفرع.
5. لا تظهر رسالة نجاح إلا بعد تأكيد الخادم للحفظ. يعرض التطبيق إيصالًا يتضمن نوع الحركة ووقت القاهرة واسم الفرع التاريخي.
6. إذا انقطع الاتصال ولم تتضح النتيجة، لا يعيد الموظف التسجيل عشوائيًا؛ يعيد الاتصال ويستخدم **التحقق من النتيجة** لاستعادة الإيصال الأصلي لنفس معرّف الطلب.

لا يحتاج الموظف إلى حساب بريد إلكتروني أو كلمة مرور خاصة بالمدير. يسلّم المدير PIN عند الإنشاء أو إعادة الضبط؛ ويظهر الرمز مرة واحدة فقط.

## الوظائف والقواعد الأساسية

| الهدف | ما يقدمه التطبيق |
|---|---|
| حساب المدير | التسجيل وتأكيد البريد واستعادة كلمة المرور، وGoogle OAuth عبر متصفح النظام وPKCE عند التفعيل |
| عزل الشركات | نطاق بيانات مستقل لكل شركة مع التحقق من الملكية في الخادم وسياسات RLS |
| الموظفون | رقم وظيفي فريد على مستوى التطبيق، PIN عشوائي من 6 خانات، حد 100 موظف نشط للشركة |
| استيراد البيانات | معاينة CSV/Excel مع أخطاء الصفوف والتكرارات، ثم اعتماد الدفعة كاملة أو رفضها بالكامل |
| المسار الوظيفي | نقل أو إنهاء خدمة أو إعادة توظيف بتاريخ سريان مع الحفاظ على سجل الحركات |
| الورديات | إعداد شركة أو فرع أو موظف مع أولوية للاستثناء المؤرخ، ودعم الورديات الليلية |
| الجلسات | جلسة واحدة نشطة لكل فرع، مستمرة أو محددة المدة؛ وإيقاف يدوي أو انتهاء تلقائي |
| QR وGPS | شرطان مستقلان يمكن تفعيلهما لكل جلسة، مع تدوير QR وإبطال الرمز السابق |
| المراجعات | كشف الحضور أو الانصراف الناقص، قرارات التأخير، وتصحيحات يدوية موثقة |
| التقارير | يومي، الحركات، والملخص؛ لا يعاد الحساب إلا بطلب تحديث صريح |
| التصدير | CSV بترميز UTF-8 مطابق لنتيجة التقرير وفلاتره |
| الإغلاق الشهري | إغلاق مستقل لكل فرع، مع عرض الموانع وإعادة فتح موثقة بسبب وإصدار |

### قواعد يجب فهمها قبل الاستخدام

- **نطاق GPS:** يحدد المدير نصف قطر موجبًا صحيحًا لكل فرع؛ القيمة الافتراضية 50 مترًا ويمكن إعادتها إلى 50 مترًا. يقارن الخادم المسافة غير المقربة بحد الفرع: يقبل <code>≤ R</code> ويرفض <code>> R</code>. قراءة GPS لها حد عمر 60 ثانية، ويعاد القياس عند ضعف الدقة. نصف قطر الفرع ليس هو دقة جهاز GPS.
- **مهلة الحركات الناجحة:** لا تُقبل حركة جديدة قبل مرور خمس دقائق كاملة على آخر حركة ناجحة، سواء كانت حضورًا أو انصرافًا. هذه المهلة منفصلة عن التأخير التدريجي والانتظار الثابت لمحاولات التحقق الفاشلة.
- **إيقاف الجلسة وانتهاؤها:** الإيقاف اليدوي يمنع الحضور والانصراف حتى استئناف الجلسة، حتى لو كان هناك حضور مفتوح. أما الانتهاء التلقائي فيمنع حضورًا جديدًا لكنه قد يسمح بإكمال انصراف مؤهل لحركة مفتوحة، بعد بقية شروط التحقق.
- **توقيت العمل:** يحسب الخادم وفق <code>Africa/Cairo</code> ويحفظ اللحظات بصيغة UTC. تُنسب الوردية الليلية إلى يوم بداية الوردية، ويُحسب الزمن المنقضي الفعلي عند تغيّر التوقيت الصيفي.
- **نتيجة غير مؤكدة:** فقدان رد الشبكة لا يعني قبول الحركة ولا رفضها. يستخدم التطبيق معرّف الطلب نفسه لاسترجاع الإيصال دون إنشاء حركة مكررة.
- **التقارير والإغلاق:** تحديث التقرير يدوي. تبقى آخر نتيجة ناجحة وتاريخها ظاهرين إذا فشل تحديث لاحق، مع بيان إن أصبحت البيانات أقدم. لا يغلق شهر الفرع ما دامت هناك ورديات لم تنتهِ أو نواقص أو قرارات معلّقة.

### مثال موثق لحساب الوقت

لورديّة من 09:00 إلى 17:00، إذا سجل الموظف 09:15–12:00 ثم 13:00–17:30:

| المؤشر | النتيجة |
|---|---:|
| الوقت المسجل فعليًا | 7 ساعات و15 دقيقة |
| الوقت داخل الوردية | 6 ساعات و45 دقيقة |
| الإضافي بعد الوردية | 30 دقيقة |
| النقص من ساعات الوردية | ساعة و15 دقيقة |
| التأخير | 15 دقيقة |
| الانقطاع داخل الوردية | ساعة واحدة |

تُحسب الفترات المتداخلة مرة واحدة، ويُحسب النقص من الوقت غير المغطى داخل الوردية. لا يُستخدم الإضافي لتعويض النقص، ولا تُجمع مؤشرات التأخير والانقطاع والخروج المبكر مرة أخرى لإنتاج نقص مضاعف. راجع [قواعد حساب الوقت](docs/01-Product/Time-Rules.md) لبقية الحالات.

## المعمارية وتنظيم المشروع

### تدفق النظام

~~~mermaid
flowchart LR
  subgraph Android["تطبيق Android · Flutter"]
    UI["الشاشات · AR RTL / EN LTR"]
    BLOC["BLoC · حالات الاستخدام"]
    REPO["Repositories · Supabase Gateway"]
    UI --> BLOC --> REPO
  end

  subgraph Backend["Supabase · PostgreSQL 17"]
    AUTH["Supabase Auth"]
    MGR["قراءات محمية وManager RPC"]
    EDGE["Edge Functions: prepare-punch / record-punch"]
    TX["معاملة تحقق وحفظ ذرية"]
    DB[("PostgreSQL · RLS · سجلات الحضور")]
    CRON["pg_cron · dawam-recover-due-work"]
    AUTH --> MGR
    MGR --> DB
    EDGE --> TX --> DB
    CRON --> DB
  end

  REPO -->|"جلسة المدير · JWT / HTTPS"| AUTH
  REPO -->|"عمليات المدير"| MGR
  REPO -->|"محاولة الموظف"| EDGE
~~~

يستخدم المدير جلسة Supabase Auth، وتتحقق قراءات الإدارة وأوامرها من ملكية الشركة. أما الموظف فيمر عبر Edge Functions مخصصة ولا يحصل على وصول عام مباشر إلى جداول الموظفين أو PIN. تنفذ PostgreSQL إعادة التحقق والحفظ الذري؛ ويستدرك مجدول <code>pg_cron</code> المهام التشغيلية المستحقة دون إعادة احتساب التقارير التاريخية تلقائيًا.

### التقنيات والطبقات

- **Flutter / Dart:** تطبيق Android وواجهة Aurora Glass والتوطين باستخدام <code>flutter_localizations</code>.
- **BLoC:** إدارة حالات الجلسة والموظفين والحضور والتقارير والمراجعات والميزات الأخرى.
- **GoRouter:** التوجيه والحماية بحسب الجلسة والاتصال ونطاق الشركة.
- **Dependency Injection:** تهيئة الاعتماديات والمستودعات من <code>lib/app/di.dart</code> عبر حقن الاعتماديات.
- **Freezed وjson_serializable:** نماذج البيانات والتحويل بين أنواع النقل.
- **Supabase:** Auth وEdge Functions وPostgreSQL 17 وRLS ومهام <code>pg_cron</code>.

تتبع الميزات تنظيمًا حسب الوظيفة، مع طبقات <code>presentation</code> و<code>domain</code> و<code>data</code> بحسب احتياج كل ميزة. هذه خريطة للتنظيم الحالي وليست ادعاءً بأن كل شاشة تستخدم جميع الطبقات.

| المسار | المسؤولية |
|---|---|
| <code>lib/app/</code> | إنشاء التطبيق، التوجيه، الاعتماديات، جلسة المدير وتنسيق نطاق الشركة |
| <code>lib/core/</code> | الإعدادات والشبكة والتصميم واللغة والتوقيت |
| <code>lib/features/</code> | <code>auth</code>, <code>organizations</code>, <code>employees</code>, <code>schedules</code>, <code>sessions</code>, <code>attendance</code>, <code>reviews</code>, <code>dashboard</code>, <code>alerts</code>, <code>reports</code>, <code>periods</code>, <code>settings</code> |
| <code>supabase/migrations/</code> | 33 ترحيل SQL أماميًا، من <code>001</code> إلى <code>033</code> |
| <code>supabase/functions/</code> | <code>prepare-punch</code> و<code>record-punch</code> |
| <code>supabase/tests/</code> | اختبارات pgTAP للعزل والقيود وقواعد الوقت |
| <code>test/</code> و<code>integration_test/</code> | اختبارات Flutter والتكامل وقبول الأجهزة |
| <code>docs/</code> | متطلبات المنتج والمعمارية وقاعدة البيانات والتصميم والتشغيل والأدلة |

للمخططات التفصيلية راجع [بنية النظام](docs/02-Architecture/System-Architecture.md)، [عقود الاتصال](docs/02-Architecture/Contracts.md)، [ERD](docs/03-Database/ERD.md) و[UML](docs/04-UML/UML.md).

## الخصوصية وحدود المنتج

- يطلب التطبيق الموقع في المقدمة فقط عند محاولة حضور أو انصراف تتطلب سياسة الفرع GPS. لا توجد صلاحية تتبع موقع في الخلفية.
- لا تُعرض إحداثيات الفرع في استجابات الموظف أو إيصالاته، ولا تصدّر إحداثيات GPS الخام في CSV.
- تحفظ رموز PIN كتجزئات مملحة في <code>employee_secrets</code>؛ لا توجد قراءة مباشرة لها من العميل، ويظهر PIN الجديد مرة واحدة فقط.
- يستخدم النظام RLS لعزل بيانات الشركات. آخر تحقق موثق بتاريخ 29 ديسمبر 2026 سجل 26/26 جدولًا عامًا محميًا بـRLS وصفر دوال RPC عامة متاحة لدور <code>anon</code>.
- لا يوجد طابور لتسجيل الحركات دون اتصال. يجب استعادة الاتصال قبل متابعة الاستخدام.
- لا يتضمن المنتج الرواتب أو الأجور أو الخصومات أو العمولات أو أي حساب مالي، ولا يدعم iOS أو تطبيق ويب في الإصدار الأول.

**ملاحظة احتفاظ مهمة:** سجلات الحضور والتعديلات وسجل التدقيق والإغلاقات الشهرية سجلات تشغيلية للشركة. أما صفوف <code>location_evidence</code> ومحاولات التسجيل المرفوضة في <code>punch_attempts</code> فهي محمية بـRLS، لكن لم تُنفذ حتى الآن مهمة حذف تلقائي مجدولة لها ولم تُعتمد مدة احتفاظ موحدة. يجب على مالك الشركة اعتماد سياسة احتفاظ قبل إدخال موظفين فعليين. التفاصيل والخيارات في [سياسة الخصوصية والتشغيل](docs/operations/privacy-and-support.md) و[سياسة الخصوصية العامة](https://dawam.minaromany.online/privacy).

## التشغيل المحلي

### المتطلبات

| الأداة | الإصدار أو الغرض |
|---|---|
| Git | لاستنساخ المستودع |
| Flutter | <code>3.44.4</code> · قناة stable |
| Dart | <code>3.12.2</code> |
| Java | <code>17</code> |
| Android SDK | <code>minSdk 24</code> و<code>targetSdk 36</code> وفق إعدادات التطبيق |
| Node.js | <code>24+</code> |
| Docker | لتشغيل Supabase المحلي وقاعدة الاختبارات |
| Supabase CLI | يستخدم المشروع <code>npx supabase</code> |

ثبت الأدوات من مصادرها الرسمية، ثم تحقق من البيئة:

~~~powershell
git --version
flutter --version
flutter doctor -v
java -version
node --version
docker --version
~~~

### 1. استنساخ المشروع وتجهيز Flutter

~~~powershell
git clone --branch main https://github.com/MinaRomanyBoles/Dawam.git
cd Dawam

flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
~~~

شغّل أوامر Flutter من مجلد المستودع. بعد توليد ملفات اللغة والنماذج، قارن التغييرات قبل اعتمادها؛ فـCI يتحقق من عدم وجود فروق توليد غير مقصودة.

### 2. تشغيل Supabase محليًا

تأكد أن Docker يعمل، ثم من جذر المستودع:

~~~powershell
npx supabase start
npx supabase status
~~~

تستخدم إعدادات المشروع PostgreSQL 17، وواجهات Supabase المحلية على المنافذ التالية:

| الخدمة | المنفذ المحلي |
|---|---:|
| Supabase API / Kong | <code>54321</code> |
| PostgreSQL | <code>54322</code> |
| Supabase Studio | <code>54323</code> |

يعرض <code>npx supabase start</code> و<code>npx supabase status</code> عنوان API ومفتاح العميل المحلي. استخدم مفتاح العميل المحلي أو publishable/anon فقط داخل التطبيق. لا تنسخ مفتاح <code>service_role</code> إلى إعدادات Flutter.

**إعداد العميل المحلي:** يقرأ التطبيق القيم عبر <code>String.fromEnvironment</code>. يدعم Flutter 3.44.4 الخيار <code>--dart-define-from-file</code> بصيغتين: كائن JSON، أو ملف بيئة بصيغة <code>KEY=VALUE</code>. ملف <code>.env.example</code> الموجود قالب <code>KEY=VALUE</code>؛ انسخه إلى ملف محلي غير متتبع باسم <code>.env</code> ثم أدخل قيمك المحلية الحقيقية (عنوان Supabase المحلي ومفتاح anon/publishable المحلي). لا تستبدل أي ملف <code>.env</code> موجود: تحقّق أولًا من عدم وجوده، وإذا كان موجودًا فافتحه وعدّله يدويًا بدل نسخه فوقه. ملف <code>.env</code> مستثنى من Git عبر <code>.gitignore</code>. ويمكنك بدلًا من ذلك إنشاء ملف JSON محلي غير متتبع إذا فضّلت صيغة JSON:

~~~powershell
if (Test-Path .env) { throw 'يوجد ملف .env بالفعل؛ لم يتم استبداله. عدّله يدويًا.' }
Copy-Item .env.example .env
# افتح .env واستبدل القيم التجريبية بقيم Supabase المحلية الحقيقية.
~~~

يحتوي القالب المنسوخ على <code>SUPABASE_URL</code> و<code>SUPABASE_ANON_KEY</code>. استبدل القيمتين بعنوان API ومفتاح العميل العام اللذين يعرضهما Supabase المحلي قبل تشغيل التطبيق. لا تضع أسرار الإنتاج أو مفتاح <code>service_role</code> في هذا الملف.

إذا فضّلت JSON، أنشئ ملفًا محليًا منفصلًا غير متتبع مثل <code>.env.json</code> بالمفاتيح نفسها:

~~~json
{
  "SUPABASE_URL": "http://127.0.0.1:54321",
  "SUPABASE_ANON_KEY": "ضع مفتاح العميل المحلي هنا",
  "GOOGLE_AUTH_ENABLED": false
}
~~~

- <code>SUPABASE_URL</code>: عنوان API الخاص ببيئة Supabase المحلية.
- <code>SUPABASE_ANON_KEY</code>: مفتاح العميل العام المحلي، وليس مفتاح <code>service_role</code>.
- <code>GOOGLE_AUTH_ENABLED</code>: اتركه <code>false</code> للتطوير المحلي ما لم تجهز مزود Google واعتماداته الخاصة بالاختبار خارج Git.

يمكن تطبيق الترحيلات المحلية المعلقة باستخدام:

~~~powershell
npx supabase migration up
~~~

لا تستخدم أوامر إعادة ضبط قاعدة بيانات مرتبطة أو بيئة إنتاجية. هذا الدليل لا يتطلب إعادة ضبط قاعدة Dawam Cloud.

### 3. تشغيل Edge Functions محليًا

تعمل <code>prepare-punch</code> و<code>record-punch</code> داخل بيئة Edge Functions. عند اختبارهما محليًا، ضع متغيرات التشغيل المحلية فقط في ملف غير متتبع مثل <code>supabase/functions/.env</code>، واجعل مفتاح الخدمة المحلي داخل runtime الخاص بالخادم فقط:

~~~bash
SUPABASE_URL=http://kong:8000
SUPABASE_SERVICE_ROLE_KEY=ضع_مفتاح_الخدمة_المحلي_هنا
~~~

ثم شغّل:

~~~bash
npx supabase functions serve --env-file supabase/functions/.env
~~~

لا تستخدم بيانات الإنتاج أو مفاتيحها في هذا الملف، ولا تضع مفتاح الخدمة في ملف إعداد Flutter أو في Git. إذا كنت تختبر الحركات عبر التطبيق، اترك جلسة Edge Functions المحلية تعمل في نافذة طرفية منفصلة.

### 4. توصيل المحاكي أو جهاز Android

تحقق أولًا من ظهور الجهاز:

~~~powershell
adb devices
~~~

عنوان <code>127.0.0.1</code> داخل Android يشير إلى الجهاز نفسه، وليس جهاز التطوير. في المحاكي يمكن استخدام عنوان المضيف <code>10.0.2.2</code> عندما تكون خدمة Supabase مربوطة بواجهة يمكن الوصول إليها من المحاكي. في بيئة Windows مع Docker داخل WSL قد تكون خدمة API مربوطة على <code>127.0.0.1</code> فقط؛ عندها استخدم تحويل ADB حتى يصل منفذ الجهاز إلى خدمة المضيف:

~~~powershell
adb reverse tcp:54321 tcp:54321
~~~

عند استخدام <code>adb reverse</code>، اترك <code>SUPABASE_URL</code> في ملف <code>.env</code> أو ملف JSON المحلي على <code>http://127.0.0.1:54321</code>، ثم شغّل:

~~~powershell
flutter run --dart-define-from-file=.env
~~~

بعد الانتهاء، أزل التحويل الذي أنشأته فقط:

~~~powershell
adb reverse --remove tcp:54321
adb reverse --list
~~~

لا تستخدم <code>adb reverse --remove-all</code> إلا إذا كنت تقصد حذف جميع تحويلات المنافذ الأخرى التي قد تكون أنشأتها.

### 5. أوامر الاختبارات والتحقق

الأوامر التالية مأخوذة من إعداد المشروع وملف CI. نفّذها من جذر المستودع بعد تجهيز الأدوات والخدمات التي يتطلبها كل اختبار:

| الفحص | الأمر | المتطلب |
|---|---|---|
| تنسيق Dart | <code>dart format --output=none --set-exit-if-changed lib test integration_test</code> | Flutter/Dart |
| تحليل Flutter | <code>flutter analyze</code> | Dependencies جاهزة |
| اختبارات Flutter | <code>flutter test</code> | Dependencies جاهزة |
| اختبارات Edge | <code>node --test supabase/functions/punch_receipt.test.ts</code> | Node.js 24+ |
| اختبارات PostgreSQL (pgTAP) | <code>npx supabase test db</code> | Supabase المحلي وDocker |
| إعادة تشغيل الترحيلات وترقيات 030/031/032 إلى 033 | <code>bash scripts/verify_migrations_upgrade.sh</code> | Bash وDocker وPostgreSQL المحلي |

سكريبت الترحيلات ينشئ قواعد بيانات اختبار مؤقتة معزولة ثم يحذفها، ولا يعيد ضبط قاعدة <code>postgres</code> العاملة. يستخدم CI اسم حاوية <code>supabase_db_dawam_app</code> افتراضيًا؛ مرّر <code>DAWAM_PG_CONTAINER</code> إذا كان اسم حاوية Docker المحلية مختلفًا.

لتشغيل اختبارات Edge Functions محليًا:

~~~bash
node --test supabase/functions/punch_receipt.test.ts
~~~

ولتنفيذ فحوص Flutter:

~~~powershell
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
~~~

تتولى GitHub Actions تشغيل مسارات Flutter وNode وSupabase/pgTAP على Pull Requests إلى <code>main</code> وعلى عمليات الدفع إلى <code>main</code>.

### 6. بناء Debug وRelease

لبناء APK تطويري محلي بعد إعداد <code>.env</code>:

~~~powershell
flutter build apk --debug --dart-define-from-file=.env
~~~

هذا بناء اختبار محلي، وليس حزمة إنتاج منشورة. كما أن بناء CI غير الإنتاجي لا يمثل إصدارًا عامًا.

تعطيل fallback الخاص بتوقيع Debug في Release مقصود. يفشل بناء Release ما لم توفر بيانات توقيع إنتاجية خارج Git، عبر <code>android/key.properties</code> (راجع <code>android/key.properties.example</code>) أو متغيرات البيئة التالية:

- <code>DAWAM_KEYSTORE_PATH</code>
- <code>DAWAM_KEYSTORE_PASSWORD</code>
- <code>DAWAM_KEY_ALIAS</code>
- <code>DAWAM_KEY_PASSWORD</code>

لا تضع ملف keystore أو كلمات المرور أو بيانات التوقيع في المستودع أو README. أمر البناء للإصدار الموقّع:

~~~powershell
flutter build apk --release --dart-define-from-file="<مسار-ملف-إعداد-العميل-الخارجي>"
~~~

حزمة <code>1.0.0+3</code> الحالية موثقة كمسودة خاصة غير منشورة، وليست تنزيلًا عامًا.

## الاختبارات والحالة الحالية

آخر حالة موثقة في المستودع بتاريخ 29 ديسمبر 2026:

| الفحص | آخر نتيجة مسجلة |
|---|---|
| <code>dart format</code> | PASS · لا توجد فروق في 160 ملفًا |
| <code>flutter analyze</code> | PASS · <code>No issues found</code> |
| <code>flutter test</code> | PASS · <code>162/162</code> |
| اختبارات Edge | PASS · <code>8/8</code> في 29 ديسمبر 2026 |
| pgTAP | آخر نجاح موثق 26 ديسمبر 2026 · 28 ملفًا و504/504 اختبارًا؛ تعذرت إعادة التشغيل في 29 ديسمبر بسبب عدم توفر Docker |
| <code>verify_migrations_upgrade.sh</code> | آخر نجاح موثق 26 ديسمبر 2026 · 4 قواعد اختبار معزولة؛ لم يُعَد تشغيله في 29 ديسمبر بسبب قيد Docker |
| مصفوفة القبول | 30 PASS و6 PARTIAL من أصل 36 حالة |

الحالات الجزئية ليست نجاحًا كاملًا، وتشمل استكمال مسح QR حي بالكاميرا، اختبار تسجيل Google بحساب ثانٍ، اختبار التزامن بهاتفين فعليين، وإتمام مراجعة GitHub مستقلة. راجع [نتائج التحقق الفعلية](docs/local/verification.md) و[المهام المتبقية](TODO.md) قبل وصف الإصدار بأنه جاهز للنشر العام.

## حل المشكلات الشائعة

- **Docker أو Supabase لا يبدأ:** تأكد من تشغيل Docker ومن تكامل WSL إن كنت تستخدمه. شغّل <code>npx supabase status</code> بعد بدء الخدمات.
- **الجهاز لا يصل إلى API المحلي:** تأكد من <code>adb devices</code>، ثم نفّذ <code>adb reverse tcp:54321 tcp:54321</code>. افحص أن <code>SUPABASE_URL</code> يطابق طريقة الاتصال.
- **ملف dart-defines لا يُقرأ:** تأكد أن الملف الممرر إلى <code>--dart-define-from-file</code> إما JSON صالح أو ملف بيئة بصيغة <code>KEY=VALUE</code>، وأنه يحتوي القيم المحلية الفعلية المطلوبة. ملف <code>.env.example</code> قالب يمكن نسخه إلى <code>.env</code> بعد التأكد من عدم وجود ملف سابق، ثم استبدال القيم التجريبية. لا تضع مفتاح <code>service_role</code> أو أي اعتماد خادم خاص في إعدادات التطبيق.
- **ملفات التوليد قديمة:** شغّل <code>flutter gen-l10n</code> ثم <code>dart run build_runner build --delete-conflicting-outputs</code>.
- **تظهر <code>backend_upgrade_required</code> عند تحديث بيانات الفرع:** تحقق من أن بيئة Supabase المحلية طبقت الترحيلات الأمامية المطلوبة، خصوصًا <code>031</code> و<code>032</code> و<code>033</code>.
- **يفشل بناء Release برسالة <code>Dawam release signing is not configured</code>:** هذا سلوك حماية مقصود؛ جهّز توقيع Release خارج Git بدل استخدام توقيع Debug.

## دليل الوثائق والمساهمة

| المجال | الوثائق |
|---|---|
| المنتج | [SRS](docs/01-Product/SRS.md) · [سجل القرارات](docs/01-Product/Decisions.md) · [قواعد حساب الوقت](docs/01-Product/Time-Rules.md) |
| المعمارية والاتصال | [بنية النظام](docs/02-Architecture/System-Architecture.md) · [تنظيم المجلدات](docs/02-Architecture/Folder-Structure.md) · [عقود الاتصال](docs/02-Architecture/Contracts.md) |
| قاعدة البيانات والأمان | [تصميم قاعدة البيانات](docs/03-Database/Database-Design.md) · [ERD](docs/03-Database/ERD.md) · [الصلاحيات وRLS](docs/03-Database/Access.md) · [UML](docs/04-UML/UML.md) |
| التصميم والتسليم | [خريطة الشاشات](docs/05-Design/Screen-Map.md) · [Aurora Glass](docs/05-Design/Aurora-Glass.md) · [مصفوفة القبول](docs/06-Delivery/Acceptance.md) · [الجاهزية](docs/06-Delivery/Readiness.md) · [نتائج التحقق](docs/local/verification.md) · [المهام المتبقية](TODO.md) |
| التشغيل والخصوصية | [Supabase المحلي](docs/local/supabase.md) · [Google OAuth المحلي](docs/local/google-auth.md) · [النشر والرجوع](docs/operations/deployment-and-rollback.md) · [المصادقة والبريد](docs/operations/auth-smtp-google.md) · [الخصوصية والدعم](docs/operations/privacy-and-support.md) |
| أدلة المستخدم | [دليل المدير](docs/guides/manager-guide-ar.md) · [دليل الموظف](docs/guides/employee-guide-ar.md) |
| الموقع | [الموقع العام](https://dawam.minaromany.online/) · [سياسة الخصوصية](https://dawam.minaromany.online/privacy) |

للمساهمة، أنشئ فرعًا مستقلًا لكل تغيير، وحدّث الوثائق والاختبارات المتأثرة، ثم افتح Pull Request إلى <code>main</code> للمراجعة المستقلة. لا تعدّل الترحيلات المنشورة أو تتجاوز فحوص CI. راجع [خطة التنفيذ](docs/06-Delivery/Implementation-Plan.md) و[CI](.github/workflows/ci.yml).

للدعم الفني أو طلبات الخصوصية: <code>minaromanyofficial@gmail.com</code>.

---

<p align="center">
  <sub>دوام · تسجيل الحضور والانصراف ووقت العمل فقط · Android</sub>
</p>
