# Dawam Production Authentication, Google OAuth & SMTP Configuration Guide (T03)

## 1. Redirect Allowlist (Supabase Auth → URL Configuration)

Configured and verified on Dawam Supabase project `kchpjxxrixxsbiaueojt` only:
- **Site URL**: `dawam://auth/callback`
- **Additional Redirect URLs**:
  - `dawam://auth/callback`
  - `dawam://auth/recovery`
- **Keep `dawam://branch` strictly excluded** from Auth redirect URLs (it belongs solely to the employee branch-selection flow).
- **Confirm Email** (`mailer_autoconfirm = false`) is enabled. Note: **Leaked Password Protection** (HaveIBeenPwned) requires Supabase Pro and remains reported as a Free-tier advisor notice.

## 2. Google Sign-In Configuration (System Browser PKCE — Q15)

Configured and verified on Google Cloud project `dawam-518916` (2026-12-26):
1. **Google Auth Platform → Branding**:
   - App name: `Dawam`
   - User support & developer contact email: `minaromanyofficial@gmail.com`
   - Application home page: `https://dawam.minaromany.online/`
   - Application privacy policy link: `https://dawam.minaromany.online/privacy`
   - Authorized domains: `kchpjxxrixxsbiaueojt.supabase.co`, `minaromany.online`
   - Google Search Console ownership verified for `https://dawam.minaromany.online/` via `site/google7334d66dafd5256c.html`
   - **Branding status**: Verified and published (`Your branding has been verified and is being shown to users`)
2. **Google Auth Platform → Data Access**:
   - Basic identity scopes only (`openid`, `email`, `profile`); 0 sensitive/restricted scopes (`Verification is not required`)
3. **Google Auth Platform → Audience**:
   - User type: `External` · Publishing status: **`In production`**
4. **Google Auth Platform → Clients → Web application**:
   - Authorized Redirect URI (exact match):
     `https://kchpjxxrixxsbiaueojt.supabase.co/auth/v1/callback`
   - Linked in **Supabase Dashboard → Dawam (`kchpjxxrixxsbiaueojt`) → Authentication → Providers → Google** (`GOOGLE_AUTH_ENABLED=true` in the private production `1.0.0+3` client build config).

## 3. Authorized SMTP Configuration (Resend)

Configured and verified on Dawam Supabase project `kchpjxxrixxsbiaueojt`:
- **Provider**: Resend Custom SMTP (`smtp.resend.com:465`, sender `"Dawam" <noreply@dawam.minaromany.online>`), using a domain-scoped `Sending access` API key restricted to `dawam.minaromany.online`.
- **Verified domain**: `dawam.minaromany.online` (`Verified` in Resend; DKIM/SPF records preserved alongside the separate Cloudflare Pages `CNAME dawam -> dawam-site.pages.dev`).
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
