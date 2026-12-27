# EventNest — Entity-Relationship (E-R) Diagram

Paste the Mermaid code below into [mermaid.live](https://mermaid.live) or preview it in VS Code to export as PNG/PDF for your proposal.

```mermaid
erDiagram
    DEPARTMENTS ||--o{ USERS : "contains"
    USERS ||--o{ SOCIETIES : "advises"
    USERS ||--o{ EVENTS : "creates"
    SOCIETIES ||--o{ EVENTS : "organizes"
    VENUES ||--o{ EVENTS : "hosts"
    EVENTS ||--o{ REGISTRATIONS : "has"
    USERS ||--o{ REGISTRATIONS : "submits"
    REGISTRATIONS ||--o{ REGISTRATION_AUDIT : "logs"

    DEPARTMENTS {
        int dept_id PK
        varchar dept_code UK
        varchar dept_name UK
    }

    USERS {
        int user_id PK
        varchar roll_no UK
        varchar full_name
        varchar email UK
        varchar password_hash
        enum role
        int dept_id FK
        timestamp created_at
    }

    SOCIETIES {
        int society_id PK
        varchar society_name UK
        text description
        int faculty_advisor_id FK
        timestamp created_at
    }

    VENUES {
        int venue_id PK
        varchar venue_name UK
        varchar building UK
        int capacity
    }

    EVENTS {
        int event_id PK
        varchar title
        text description
        enum category
        int society_id FK
        int venue_id FK
        date event_date
        time start_time
        time end_time
        int max_seats
        int available_seats
        enum status
        int created_by FK
        timestamp created_at
    }

    REGISTRATIONS {
        int reg_id PK
        int event_id FK
        int user_id FK
        timestamp reg_date
        enum status
        enum attendance_status
    }

    REGISTRATION_AUDIT {
        int audit_id PK
        int reg_id FK
        enum action
        timestamp action_ts
    }
```
