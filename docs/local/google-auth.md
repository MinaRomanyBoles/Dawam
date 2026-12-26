# تفعيل Google في بيئة اختبار Dawam

Google يبقى معطّلًا حتى تتوفر بيانات اعتماد خارج Git. لا تُستخدم اعتمادات أي مشروع آخر.

## الحالة الحالية

- المشروع السحابي: Dawam.
- المزوّد: غير مفعّل.
- callback الخادم: `https://kchpjxxrixxsbiaueojt.supabase.co/auth/v1/callback`
- عودة التطبيق للدخول: `dawam://auth/callback`
- عودة الاستعادة: `dawam://auth/recovery`
- رابط الفرع منفصل: `dawam://branch`

## أقصر خطوات الشاشة

1. في Google Auth Platform أنشئ عميل OAuth من نوع Web application لمشروع Dawam، مع شاشة موافقة وحساب الاختبار المصرّح.
2. الصق callback أعلاه في العميل.
3. في لوحة Dawam: Authentication → Providers → Google. أدخل Client ID وClient Secret هناك فقط، ثم فعّل المزوّد.
4. في Authentication → URL Configuration أبقِ `dawam://auth/callback` و`dawam://auth/recovery`، ولا تخلطهما مع `dawam://branch`.
5. ابنِ اختبار الهاتف فقط مع `GOOGLE_AUTH_ENABLED=true` بعد تفعيل المزوّد.
6. اختبر الإلغاء ثم النجاح والعودة والقفل بعد الخلفية والخروج على الهاتف. لا تنسخ جلسة الهاتف إلى المحاكي.

لا يُدَّعى نجاح Google ما لم يكتمل التدفق على جهاز فعلي بجلسة Supabase حقيقية. لا ترسل السر في المحادثة.
