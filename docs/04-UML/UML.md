# مخططات UML

تشرح الرسوم كيف تنتقل المسؤولية بين الشاشة والخادم، وكيف تتغير حالة الحضور والشهر. أسماء الأصناف والعمليات مقترحة. لم تُنشأ ملفات تنفيذ.

## الأصناف في ميزة الحضور

```mermaid
classDiagram
    direction TB
    class PunchPage {
        +showOutcome()
        +requestReading()
    }
    class PunchBloc {
        +submit()
        +retry()
        +clear()
    }
    class RecordPunch {
        +execute()
    }
    class PunchRepository {
        <<interface>>
        +prepare()
        +submit()
    }
    class SupabasePunchRepository {
        +prepare()
        +submit()
    }
    class PunchReceipt {
        +requestId
        +punchId
        +occurredAt
    }
    PunchPage --> PunchBloc : event
    PunchBloc --> RecordPunch : delegates
    RecordPunch --> PunchRepository : uses
    SupabasePunchRepository ..|> PunchRepository
    PunchRepository ..> PunchReceipt : returns
```

## تسلسل محاولة الموظف

```mermaid
sequenceDiagram
    actor U as Employee
    participant P as Flutter
    participant F as Edge
    participant D as PostgreSQL
    U->>P: ID, PIN, action and optional QR
    P->>F: Prepare with request ID
    F->>D: Check credentials, assignment and policy
    alt Rejected
        F-->>P: Generic failure or retry delay
    else Previously committed
        F-->>P: Original verified receipt
    else Eligible
        F-->>P: Challenge and requirements
        opt Location required
            P->>P: Capture current reading
        end
        P->>F: Submit proof with same request ID
        F->>D: Recheck under lock and commit once
        D-->>F: Receipt or rejection
        F-->>P: Outcome
    end
    P-->>U: Show result and clear inputs
```

إذا انقطع الاتصال قبل وصول الرد تُستعاد نتيجة الطلب بنفس المعرّف بعد التحقق، ولا يظهر نجاح لحركة مجهولة النتيجة.

## حالات فترة الحضور

```mermaid
stateDiagram-v2
    [*] --> Open : IN
    [*] --> MissingIn : Unpaired OUT
    Open --> Open : Shift end alert
    Open --> Complete : Eligible OUT
    Open --> MissingOut : Deadline or newer IN
    MissingOut --> Complete : Manager supplies OUT
    MissingIn --> Complete : Manager supplies IN
    MissingIn --> Voided : Documented invalid movement
    Complete --> [*]
    Voided --> [*]
```

يمثل الرسم فترة واحدة. حضور جديد يفتح فترة مستقلة ويترك السابقة ناقصة. الإبطال يخص أصل الحركة الخاطئ، ولا يُستخدم لإقفال حضور صحيح ينقصه وقت خروج.

## تصحيح حركة من المدير

```mermaid
sequenceDiagram
    actor M as Manager
    participant A as ReviewCubit
    participant R as Manager RPC
    participant D as PostgreSQL
    M->>A: Correct time and provide reason
    A->>R: Submit with expected version
    R->>D: Check owner, version and both periods
    alt Closed or outdated
        D-->>A: Conflict and reload
    else Allowed
        D->>D: Append revision and audit
        D->>D: Repair intervals and advance versions
        D-->>R: Commit
        R-->>A: Updated day and stale flag
    end
    A-->>M: Show result
```

## قراءة التقرير وتحديثه

```mermaid
sequenceDiagram
    actor M as Manager
    participant A as ReportsCubit
    participant R as Report RPC
    participant D as PostgreSQL
    M->>A: Open report with filters
    A->>R: Read latest matching result
    R->>D: Check owner and source versions
    D-->>A: Rows, timestamp and freshness or empty
    opt Explicit refresh
        M->>A: Refresh
        A->>R: Request one snapshot
        R->>D: Read consistently and save atomically
        alt Committed
            D-->>A: Result with new timestamp
        else Failed
            R-->>A: Keep previous successful result
        end
    end
    A-->>M: Display latest successful run
```

## حالات إغلاق شهر الفرع

```mermaid
stateDiagram-v2
    [*] --> Open
    Open --> Checking : Manager requests closure
    Checking --> Open : Missing data or pending decision
    Checking --> Closed : Atomic validation and snapshot
    Closed --> Open : Owner reopens with reason
```

يفحص الخادم نهاية آخر وردية منسوبة للشهر، واكتمال الحركات، وقرارات التأخير المعلقة، واتساق نسخة البيانات. تظهر موانع الإغلاق للمدير مرتبطة بالأيام المتأثرة. يبقى الإصدار السابق قابلًا للتدقيق بعد إعادة الفتح.
