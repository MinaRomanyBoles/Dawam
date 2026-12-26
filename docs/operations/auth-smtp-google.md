# Dawam Production Authentication, Google OAuth & SMTP Configuration Guide (T03)

## 1. Redirect Allowlist (Supabase Auth → URL Configuration)

Configure on Dawam Supabase project `kchpjxxrixxsbiaueojt` only:
- **Site URL**: `dawam://auth/callback`
- **Additional Redirect URLs**:
  - `dawam://auth/callback`
  - `dawam://auth/recovery`
- **Keep `dawam://branch` strictly excluded** from Auth redirect URLs (it belongs solely to the employee branch-selection flow).
- Enable **Confirm Email** (`mailer_autoconfirm = false`) and **Leaked Password Protection** (HaveIBeenPwned check flagged by Supabase security advisor).

## 2. Google Sign-In Configuration (System Browser PKCE — Q15)

1. Open **Google Cloud Console → Google Auth Platform → Branding / Audience**:
   - Configure the Dawam app name, support email, and set publishing status to **In production** when ready for external managers beyond test users.
2. Open **Google Auth Platform → Clients → Create Client → Web application**:
   - Name: `Dawam Supabase Auth (Web)`
   - Authorized Redirect URI (exact match):
     `https://kchpjxxrixxsbiaueojt.supabase.co/auth/v1/callback`
3. Copy the Web **Client ID** and **Client Secret** into **Supabase Dashboard → Dawam (`kchpjxxrixxsbiaueojt`) → Authentication → Providers → Google**, and enable the provider.
4. Set `GOOGLE_AUTH_ENABLED=true` **only** in the private production client build config (`$prodConfig`) after testing interactive sign-in, cancellation, background lock (`Q16`), and sign-out on a real device.

## 3. Authorized SMTP Configuration

In **Supabase Dashboard → Authentication → SMTP Settings**:
- Enable **Custom SMTP** using an authorized transactional provider (e.g., Postmark, Resend, AWS SES, or verified corporate SMTP).
- Configure SPF, DKIM, and DMARC records on the verified sender domain (e.g., `no-reply@<dawam-domain>`).
- Keep rate limits conservative and never use bulk mail or the owner's personal mailbox for automated load testing.

## 4. Localized Email Templates (Arabic + English)

### Confirm Signup (`Confirm your Dawam account · تأكيد حسابك في دوام`)
```html
<div dir="rtl" style="font-family: sans-serif; color: #181B2D; line-height: 1.7;">
  <h2>تأكيد حسابك في دوام</h2>
  <p>مرحبًا، اضغط على الرابط التالي لتأكيد بريدك الإلكتروني وتفعيل حساب المدير في تطبيق دوام:</p>
  <p><a href="{{ .ConfirmationURL }}">تأكيد الحساب</a></p>
  <p style="color: #53596F; font-size: 13px;">إذا لم تطلب إنشاء هذا الحساب، يمكنك تجاهل هذه الرسالة بأمان.</p>
</div>
<hr style="border: none; border-top: 1px solid #E6E9F5; margin: 24px 0;" />
<div dir="ltr" style="font-family: sans-serif; color: #181B2D; line-height: 1.6;">
  <h2>Confirm your Dawam manager account</h2>
  <p>Open the link below to confirm your email address and activate your Dawam account:</p>
  <p><a href="{{ .ConfirmationURL }}">Confirm email</a></p>
  <p style="color: #53596F; font-size: 13px;">If you did not request this account, you can safely ignore this email.</p>
</div>
```

### Reset Password (`Reset your Dawam password · إعادة تعيين كلمة مرور دوام`)
```html
<div dir="rtl" style="font-family: sans-serif; color: #181B2D; line-height: 1.7;">
  <h2>إعادة تعيين كلمة المرور</h2>
  <p>اضغط على الرابط التالي لفتح تطبيق دوام وتعيين كلمة مرور جديدة لحساب المدير:</p>
  <p><a href="{{ .ConfirmationURL }}">إعادة تعيين كلمة المرور</a></p>
  <p style="color: #53596F; font-size: 13px;">إذا لم تطلب إعادة التعيين، تجاهل الرسالة وستبقى كلمة مرورك الحالية كما هي.</p>
</div>
<hr style="border: none; border-top: 1px solid #E6E9F5; margin: 24px 0;" />
<div dir="ltr" style="font-family: sans-serif; color: #181B2D; line-height: 1.6;">
  <h2>Reset your Dawam password</h2>
  <p>Open the link below to return to Dawam and choose a new manager password:</p>
  <p><a href="{{ .ConfirmationURL }}">Reset password</a></p>
  <p style="color: #53596F; font-size: 13px;">If you did not request a password reset, ignore this email and your password will remain unchanged.</p>
</div>
```
