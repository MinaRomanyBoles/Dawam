# دوام | دليل ما قبل البرمجة

**الإصدار 1.0 · 24 ديسمبر 2026** — وثائق تطبيق حضور وانصراف على Android. تضم الوثائق متطلبات المنتج ومواصفاته التقنية ورسوماته القابلة للتحرير قبل التنفيذ.

## ملخص القرارات

| المجال | القرار |
|---|---|
| المنصة | تطبيق Android واحد بمسارين منفصلين للمدير والموظف |
| التقنية | Flutter وSupabase، تنظيم حسب الميزة، BLoC، وAurora Glass بالعربية والإنجليزية |
| الهوية | مدير واحد لكل شركة، ومعرّف موظف فريد عالميًا يحدد الشركة والفرع دون QR عند تعطيل شرطه |
| الحركة | اتصال إلزامي، وقت الخادم وقراءة موقع عند الطلب، دون حسابات مالية |
| المتابعة | لوحة وتنبيهات تلقائية. التقارير تُحسب عند التحديث اليدوي، والإغلاق لكل فرع على حدة |

## دليل القراءة

| القسم | الملفات |
|---|---|
| 01 · المنتج | [المتطلبات](docs/01-Product/SRS.md) · [سجل الإجابات](docs/01-Product/Decisions.md) · [حساب الوقت](docs/01-Product/Time-Rules.md) |
| 02 · البنية | [بنية النظام](docs/02-Architecture/System-Architecture.md) · [المجلدات](docs/02-Architecture/Folder-Structure.md) · [عقود الاتصال](docs/02-Architecture/Contracts.md) |
| 03 · البيانات | [قاموس الجداول](docs/03-Database/Database-Design.md) · [ERD](docs/03-Database/ERD.md) · [الصلاحيات والخصوصية](docs/03-Database/Access.md) |
| 04 · السلوك | [مخططات UML](docs/04-UML/UML.md) |
| 05 · الواجهات | [خريطة الشاشات](docs/05-Design/Screen-Map.md) · [مرجع Aurora Glass](docs/05-Design/Aurora-Glass.md) |
| 06 · التسليم | [الجاهزية والافتراضات](docs/06-Delivery/Readiness.md) · [خطة التنفيذ](docs/06-Delivery/Implementation-Plan.md) · [اختبارات القبول](docs/06-Delivery/Acceptance.md) |

## استخدام الوثائق

ترتبط المتطلبات برموز R والإجابات برموز Q واختبارات القبول برموز T. يضم كل رسم مصدر Mermaid داخل ملفه.

قرارات المنتج مثبتة وفق آخر SRS وإجابات الاستبيان. تصميم الجداول وأسماء العمليات وترتيب التنفيذ مقترحات هندسية لتحقيقها. يجمع ملف الجاهزية القيم التي تحتاج تثبيتًا قبل الميزة المعنية. لا توجد في الحزمة حسابات حقيقية أو مفاتيح اتصال أو ترحيلات قاعدة بيانات.

## مراجع تقنية للتنفيذ لاحقًا

- [Flutter architecture](https://docs.flutter.dev/app-architecture/guide) · [flutter_bloc](https://pub.dev/packages/flutter_bloc) · [Android file picker](https://developer.android.com/training/data-storage/shared/documents-files)
- [Supabase RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) · [Database functions](https://supabase.com/docs/guides/database/functions) · [Edge Function authentication](https://supabase.com/docs/guides/functions/auth) · [API keys](https://supabase.com/docs/guides/api/api-keys)
- [Mobile redirects](https://supabase.com/docs/guides/auth/native-mobile-deep-linking) · [PKCE](https://supabase.com/docs/guides/auth/sessions/pkce-flow) · [Cron](https://supabase.com/docs/guides/cron) · [Backups](https://supabase.com/docs/guides/platform/backups)

تحتاج الروابط الخارجية فقط إلى الإنترنت.
