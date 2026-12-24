# تفعيل Google في بيئة اختبار محلية

Google يبقى معطّلًا في `supabase/config.jsonc` حتى تتوفر بيانات اعتماد خارج Git.

## ما يحتاجه التفعيل

1. عميل OAuth من نوع Web في Google Cloud، مع شاشة موافقة وحساب اختبار مصرّح به.
2. عنوان callback الذي يعرضه خادم Supabase المحلي لمسار `/auth/v1/callback`.
3. إدخال Client ID وClient Secret في إعداد الخادم المحلي فقط، وليس في Git أو APK أو dart-define.
4. الإبقاء على وجهة عودة التطبيق `dawam://auth/callback`، ومسار الاستعادة `dawam://auth/recovery`.
5. تشغيل التطبيق مع `--dart-define=GOOGLE_AUTH_ENABLED=true` بعد تفعيل المزوّد على الخادم.

لا يُدَّعى نجاح Google ما لم يكتمل التدفق على جهاز فعلي بجلسة Supabase حقيقية.
