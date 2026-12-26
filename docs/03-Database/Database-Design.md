# تصميم قاعدة البيانات

نموذج منطقي مقترح لـ PostgreSQL في Supabase. يحدّد الكيانات والحقول والقيود التي يجب إثباتها بالاختبارات قبل إصدار أي ترحيل. للمخططات راجع [ERD](ERD.md) وللصلاحيات [مصفوفة الوصول](Access.md).

## اصطلاحات المفاتيح والأنواع

- معرّف الصف الداخلي `id` من نوع UUID. في الجداول التابعة يكون المفتاح الأساسي `company_id + id` ما لم يذكر مفتاح طبيعي. كل مرجع بين جداول الشركة يتضمن `company_id`. تضاف هوية الفرع إلى المراجع التي يجب أن تتطابق فيها الفروع. تُنشأ قيود فرادة مقابلة لكل مفتاح مشار إليه.
- معرّف الموظف المرئي `employee_code` نص مطبّع فريد عالميًا، مستقل عن المفتاح الداخلي. لا يعاد تخصيصه بعد الأرشفة. يحتفظ النظام بالأصفار البادئة. تتوفر إعادة التوظيف داخل نفس الشركة.
- اللحظات `timestamptz`، تاريخ الدوام `date`، النطاقات `daterange` و`tstzrange` ببداية مشمولة ونهاية مستبعدة. القيم الزمنية المجمّعة بميكروثانية صحيحة `bigint` غير سالبة. قيمة `NULL` تعني مجهولًا أو غير منطبق حسب الحالة. لا تُحوَّل إلى صفر.
- السجلات القابلة للتعديل لها `version` متزايد ووقت تحديث. يحدد الأرشيف `archived_at`. لا حذف متسلسل لسجل حضور تاريخي. يفرض الخادم صيغة وإصدار أي محتوى `jsonb` قبل الحفظ.

## 1 · الهوية والهيكل

| الجدول | الحقول المميزة | القيود |
|---|---|---|
| `companies` | id, owner_id, name, archived_at | المالك مرجع إلزامي واحد إلى auth.users، يمكنه امتلاك عدة شركات |
| `branches` | name, latitude, longitude, verification_radius_m | زوج إحداثيات صالح معًا، إلزامي عند تفعيل الموقع؛ `verification_radius_m` عدد صحيح موجب بالمتر (الافتراضي 50) قابل للتخصيص لكل فرع مع `version` لمنع تضارب التعديل |
| `departments` | branch_id, name | فريد بالفرع بعد تطبيع الاسم |
| `employees` | employee_code, name, archived_at | قيد فرادة عام للكود وحد 100 نشط في معاملة مقفلة على الشركة |
| `employee_secrets` | employee_id, pin_hash, credential_version, changed_at | صف خاص لكل موظف، المفتاح الشركة والموظف. إعادة الضبط تبطل الدليل السابق |
| `assignments` | employee_id, branch_id, department_id?, active_dates, entry_reason | نطاقات خدمة غير متداخلة للموظف، والقسم إن وجد يتبع الفرع. الفجوات خارج الخدمة |
| `transfers` | employee_id, from_assignment_id, to_branch_id, to_department_id?, effective_on, state | طلب نقل مؤرخ. فحص عند النفاذ، لا تغيير في التكليف عند التعذر |

## 2 · الجدول والتقويم

| الجدول | الحقول المميزة | القيود |
|---|---|---|
| `schedule_versions` | branch_id?, employee_id?, active_dates, week_pattern, timezone | كلاهما فارغ للشركة أو أحدهما فقط. لا تداخل داخل نفس النطاق. نمط أسبوعي بوردية واحدة كحد أقصى لكل يوم |
| `exceptions` | branch_id?, employee_id?, workday, kind, shift_override?, reason | تمييز holiday وrest وleave وmission وexempt وshift. فرادة النطاق واليوم والنوع مع مراعاة الحقول الفارغة |
| `shift_instances` | assignment_id, employee_id, branch_id, workday, schedule_id?, starts_at?, ends_at?, day_kind, flags, rule_snapshot | صف واحد للموظف ويوم الإسناد حتى في الراحة. يحفظ حدود UTC والإعداد الفعلي. جدول مفقود يفتح مراجعة |

## 3 · بوابة الفرع والحركة

| الجدول | الحقول المميزة | القيود |
|---|---|---|
| `branch_tokens` | branch_id, token_digest, issued_at, revoked_at? | بصمة فريدة ورمز سارٍ واحد للفرع، مستقل عن تجديد الجلسة |
| `sessions` | branch_id, validity, state, stopped_at? | جلسات التفعيل غير متداخلة. التوقف اليدوي مميز عن انتهاء الصلاحية الزمني |
| `policy_versions` | branch_id, session_id, revision, requires_qr, requires_location, lat?, lng?, verification_radius_m, effective_at | إصدار فريد داخل الجلسة يحتفظ بموقع الفرع ونصف قطر التحقق المطبّقين وقت المحاولة (`verification_radius_m > 0`) |
| `punch_attempts` | request_id, employee_id, branch_id, policy_id?, action, result, reason_code?, received_at, credential_version | طلب نهائي فريد بعد توثيق الهوية. المرفوض بلا حركة. لا تحفظ PIN أو سر الرمز أو بيانات الدخول |
| `location_evidence` | attempt_id, lat, lng, accuracy_m, measured_at, distance_m?, verdict, reason_code? | صفر أو دليل واحد لكل محاولة ذات قراءة. يشمل الرفض عند توفر القراءة. لا سجل عند تعطيل الموقع أو غياب القراءة |
| `punches` | employee_id, branch_id, assignment_id, shift_id, attempt_id?, action, occurred_at, source, actor_id?, reason? | أصل ثابت. لكل محاولة مقبولة حركة واحدة فقط. الإدخال اليدوي يتطلب مديرًا وسببًا دون دليل جغرافي مصطنع |
| `punch_revisions` | punch_id, revision, effective_action, occurred_at, shift_id, voided, reason, actor_id, changed_at | مفتاح الشركة والحركة والإصدار. أحدث إصدار سارٍ يحدد القيمة الفعلية مع إبقاء الأصل |

## 4 · التشغيل والتدقيق

| الجدول | الحقول المميزة | القيود |
|---|---|---|
| `intervals` | employee_id, shift_id, entry_id?, exit_id?, state | open أو complete أو missing_in أو missing_out. طرفا الفترة لنفس الموظف، لا إعادة استخدام حركة، وفترة مفتوحة واحدة |
| `reviews` | shift_id, kind, source_key, status, decision?, decided_by?, decided_at?, reason? | منع تكرار الحالة المفتوحة لنفس السبب. القرار اليدوي يتضمن قيمة موثقة وصاحبها |
| `operational_days` | shift_id, status, partial, recorded, inside, covered, before_shift, after_shift, off_day, late, early, gap, shortfall, computed_at, source_version | صف تشغيلي وحيد للموظف واليوم عبر shift_id. يُعاد اشتقاقه عند تغيير الأصل. مؤشرات النقص والإعفاء حسب قواعد الوقت |
| `alerts` | branch_id, kind, source_key, raised_at, resolved_at? | تنبيه مفتوح واحد لكل سبب. يعالج السبب قبل إغلاق التنبيه |
| `audit_events` | actor_id, entity_type, entity_key, action, reason, old_values, new_values, event_time | سجل إضافي فقط للإجراءات الإدارية. تُحجب الأسرار والإحداثيات الشخصية من النسخ الوصفية |

## 5 · التثبيت والتقارير

| الجدول | الحقول المميزة | القيود |
|---|---|---|
| `branch_periods` | branch_id, month_start, source_version, state | صف لكل فرع وأول يوم من الشهر. كل تغيير مؤثر يرفع الإصدار في نفس المعاملة |
| `closures` | period_id, revision, source_version, closed_by, closed_at, snapshot, reopened_by?, reopened_at?, reopen_reason? | نسخة إغلاق سارية واحدة للفترة. تحفظ مراجع الأصول وإصدارات التعديلات والقرارات والجدول وقاعدة الحساب. تبقى النسخ السابقة |
| `report_runs` | report_type, filters, filter_key, source_versions, calculated_at, initiated_by, request_id, row_count | مفتاح النتيجة يشمل الشركة والنوع وكل الفلاتر. لا تحل نتيجة فاشلة أو أقدم محل أحدث نجاح |
| `report_rows` | run_id, row_no, row_kind, payload | مفتاح الشركة والنتيجة ورقم الصف. قيم ثابتة تطابق الشاشة والتصدير، بلا أسرار أو إحداثيات |

## سلامة الكتابة والاستعلام

1. تربط قيود مركبة الموظف والتكليف والفرع، والفرع والجلسة وإصدار السياسة، والحركة وصاحبها. يعالج فحص الخادم داخل المعاملة ترتيب الدخول والخروج ونوعهما وحدود الربط. قيود الاستبعاد تمنع تداخل نطاقات التكليف والجدول والجلسة النشطة.
2. يفهرس النظام المالك، والكود العالمي، والتكليف حسب الموظف والتاريخ، والحركة حسب الموظف واللحظة، والأيام حسب الفرع وتاريخ العمل، والتنبيهات غير المحسومة، وآخر تقرير حسب الشركة والمفتاح ووقت الحساب. يستخدم فهرسًا جزئيًا للفترة المفتوحة والرمز الساري والمراجعة النشطة.
3. مفتاح التصفية يُشتق من الحقول المطبّعة مع الاحتفاظ بالقيم ومطابقتها عند الاسترجاع. يتضمن سجل المصدر كل فروع وأشهر التقرير وإصداراتها. عند تغير عضوية نطاق «كل الفروع» تعاد مقارنة قائمة الفروع أيضًا.
4. تُحسب النتيجة بقراءة متسقة. تُنشر صفوفها وبياناتها معًا. تقارن إصداراتها عند العرض لتحديد إن كانت قديمة. النسخة المغلقة تحفظ مدخلات الحساب تحت إصدار ثابت ويمكن تحديث التقرير منها يدويًا.
5. عند تعديل ينقل حركة بين يومين أو شهرين، افحص فترات المصدر والوجهة والأيام المجاورة المتأثرة بالربط. امنع التعديل إن مسّ فترة مغلقة. تعاد تسوية النطاق المتأثر فقط.
6. خزّن التحديات المؤقتة وعدادات التقييد في مخزن خادمي مشترك قصير العمر، منفصل عن أرشيف الحضور. لا تعتمد على ذاكرة نسخة واحدة من Edge Function. يحدَّد تخزينها الفيزيائي في مرحلة التنفيذ.
