# مخططات علاقات البيانات

خمسة مخططات تغطي النموذج المنطقي. الكيان المتكرر بين رسمين هو الجدول نفسه. يشرح [قاموس البيانات](Database-Design.md) حقول المراجع المركبة والقيود، بما فيها إلزام كل علاقة بنطاق الشركة.

## الشركة والمسار الوظيفي

```mermaid
erDiagram
    direction TB
    auth_users ||--o{ companies : owns
    companies ||--o{ branches : contains
    companies ||--o{ employees : employs
    branches ||--o{ departments : groups
    employees ||--|| employee_secrets : verifies
    employees ||--o{ assignments : serves
    branches ||--o{ assignments : places
    departments o|--o{ assignments : assigns
    assignments ||--o{ transfers : originates
    branches ||--o{ transfers : receives
    employees {
        uuid company_id PK
        uuid id PK
        text employee_code UK
    }
    assignments {
        uuid employee_id FK
        uuid branch_id FK
        daterange active_dates
    }
```

الرمز العالمي يحدد سجل موظف واحدًا، ويحدد تاريخ التكليف فرعه. لا يؤدي النقل لتعديل الحركة الأصلية.

## التقويم والوردية

```mermaid
erDiagram
    direction TB
    companies ||--o{ schedule_versions : owns
    companies ||--o{ exceptions : defines
    branches o|--o{ schedule_versions : narrows
    employees o|--o{ schedule_versions : overrides
    branches o|--o{ exceptions : scopes
    employees o|--o{ exceptions : receives
    assignments ||--o{ shift_instances : anchors
    schedule_versions o|--o{ shift_instances : supplies
    shift_instances ||--o| operational_days : summarizes
    shift_instances {
        date workday
        timestamptz starts_at
        timestamptz ends_at
        text day_kind
    }
```

قد يغيب الجدول عند وجود حالة مراجعة. تُنسخ مراجع الاستثناءات المؤثرة إلى لقطة إعداد اليوم.

## التحقق والأدلة

```mermaid
erDiagram
    direction TB
    branches ||--o{ branch_tokens : rotates
    branches ||--o{ sessions : runs
    sessions ||--|{ policy_versions : applies
    policy_versions o|--o{ punch_attempts : checks
    employees ||--o{ punch_attempts : initiates
    punch_attempts ||--o| location_evidence : captures
    punch_attempts o|--o| punches : accepts
    punch_attempts {
        uuid request_id UK
        text result
        text reason_code
    }
    policy_versions {
        int revision
        boolean requires_location
        int verification_radius_m
    }
    location_evidence {
        uuid attempt_id FK
        float lat
        float lng
        float accuracy_m
        float distance_m
    }
```

توجد محاولة مقبولة لكل حركة ذاتية فقط. يظل الإدخال اليدوي معروف المصدر من دون محاولة أو قراءة مصطنعة.

## الربط والمراجعة

```mermaid
erDiagram
    direction TB
    assignments ||--o{ punches : identifies
    shift_instances ||--o{ punches : records
    punches ||--o{ punch_revisions : preserves
    shift_instances ||--o{ intervals : groups
    punches o|--o| intervals : entry
    punches o|--o| intervals : exit
    shift_instances ||--o{ reviews : requires
    branches ||--o{ alerts : raises
    companies ||--o{ audit_events : audits
```

قد ينقص أحد طرفي الفترة فقط. ترتبط الأحداث والتنبيهات بنوع المصدر ومفتاحه، وتُفحص صلاحية مرجع المصدر في أمر الحفظ.

## الفترات والتقارير

```mermaid
erDiagram
    direction TB
    companies ||--o{ branches : owns
    branches ||--o{ branch_periods : partitions
    branch_periods ||--o{ closures : freezes
    companies ||--o{ report_runs : requests
    report_runs ||--o{ report_rows : includes
    branch_periods {
        uuid branch_id FK
        date month_start
        bigint source_version
    }
    closures {
        uuid period_id FK
        int revision
        timestamptz closed_at
    }
    report_runs {
        text filter_key
        jsonb source_versions
        timestamptz calculated_at
    }
```

يمكن أن يغطي التقرير أكثر من فرع وشهر. يحفظ `source_versions` مراجع الفترات وإصداراتها عند الحساب حتى يظل معنى النتيجة السابقة معلومًا بعد التعديل.
