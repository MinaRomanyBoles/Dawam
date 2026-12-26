# دوام | الحضور والانصراف على Android

**حالة المشروع في 26 ديسمبر 2026** · تطبيق Android للحضور والانصراف بـFlutter وSupabase وفق نظام التصميم **Aurora Glass** بالعربية (RTL) والإنجليزية (LTR)، مع عزل كامل للشركات عبر RLS و26 حزمة pgTAP (458 اختبارًا) و142 اختبار وحدة/واجهة وGitHub Actions CI.

**[المهام المتبقية](TODO.md)** · **[نتائج التحقق الفعلية](docs/local/verification.md)** · **[أدلة التشغيل والترحيل والنسخ الاحتياطي](docs/operations/deployment-and-rollback.md)** · **[أدلة الاستخدام (عربي/EN)](docs/guides/manager-guide-ar.md)**

## ملخص الهوية والقرارات

| المجال | القرار |
|---|---|
| المنصة والهوية | تطبيق Android (`com.dawam.dawam`, الإصدار `1.0.0+1`, `minSdk 24`, `targetSdk 36`) بمسارين منفصلين للمدير والموظف |
| التقنية | Flutter + `flutter_bloc` + `go_router` + Supabase (PostgreSQL + RLS + Edge Functions + `pg_cron`) |
| الهوية والأمان | مدير واحد لكل شركة مع قفل فوري عند مغادرة التطبيق (`Q16`)، ومعرّف موظف فريد عالميًا + PIN مجزأ على الخادم |
| الحركة | اتصال إلزامي، وقت الخادم (توقيت القاهرة)، قراءة GPS عند الطلب فقط، وإيصال كامل يحفظ اسم الفرع تاريخيًا |
| المتابعة | لوحة وتنبيهات تلقائية (`dawam-recover-due-work`)؛ التقارير تُحدَّث يدويًا فقط؛ إغلاق وإعادة فتح الشهر لكل فرع على حدة |

## دليل الوثائق

| القسم | الملفات |
|---|---|
| 01 · المنتج | [المتطلبات](docs/01-Product/SRS.md) · [سجل القرارات](docs/01-Product/Decisions.md) · [حساب الوقت](docs/01-Product/Time-Rules.md) |
| 02 · البنية | [بنية النظام](docs/02-Architecture/System-Architecture.md) · [المجلدات](docs/02-Architecture/Folder-Structure.md) · [عقود الاتصال](docs/02-Architecture/Contracts.md) |
| 03 · البيانات | [قاموس الجداول](docs/03-Database/Database-Design.md) · [ERD](docs/03-Database/ERD.md) · [الصلاحيات والخصوصية](docs/03-Database/Access.md) |
| 04 · السلوك | [مخططات UML](docs/04-UML/UML.md) |
| 05 · الواجهات | [خريطة الشاشات](docs/05-Design/Screen-Map.md) · [مرجع Aurora Glass](docs/05-Design/Aurora-Glass.md) · [قياسات Stitch](docs/05-Design/stitch/README.md) |
| 06 · التسليم | [المهام](TODO.md) · [الجاهزية](docs/06-Delivery/Readiness.md) · [خطة التنفيذ](docs/06-Delivery/Implementation-Plan.md) · [اختبارات القبول](docs/06-Delivery/Acceptance.md) |
| التشغيل والخصوصية | [النشر والترحيل والرجوع](docs/operations/deployment-and-rollback.md) · [النسخ الاحتياطي والاستعادة](docs/operations/backup-restore-runbook.md) · [قوالب البريد وGoogle OAuth](docs/operations/auth-smtp-google.md) · [الخصوصية والصلاحيات والدعم](docs/operations/privacy-and-support.md) |
| أدلة المستخدم | [دليل المدير (عربي)](docs/guides/manager-guide-ar.md) · [Manager Guide (EN)](docs/guides/manager-guide-en.md) · [دليل الموظف (عربي)](docs/guides/employee-guide-ar.md) · [Employee Guide (EN)](docs/guides/employee-guide-en.md) |
| التشغيل المحلي | [Supabase المحلي](docs/local/supabase.md) · [Google Auth](docs/local/google-auth.md) · [نتائج التحقق](docs/local/verification.md) |

## أوامر التحقق السريع

```powershell
flutter pub get
flutter gen-l10n
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
node --test supabase/functions/punch_receipt.test.ts
npx supabase test db
```

> لا يتضمن المستودع أي مفاتيح خدمة أو ملفات توقيع أو نسخ احتياطية أو بيانات حقيقية. لبناء إصدار موقّع، وفّر ملف `android/key.properties` خارج Git وفق القالب [android/key.properties.example](android/key.properties.example).
