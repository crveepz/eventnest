# EventNest — Normalization up to BCNF

Start with an unnormalized flat event registration sheet:

`RAW_REGISTRATION(reg_id, user_id, roll_no, full_name, email, dept_id, dept_code, dept_name, event_id, title, category, society_id, society_name, venue_id, venue_name, building, capacity, event_date, start_time, end_time, status, attendance_status)`

## 1NF (First Normal Form)
- Every column holds atomic values (single phone/email per row, no comma-separated lists of events or participants).
- Unique primary key `reg_id` identifies each registration row.

## 2NF (Second Normal Form)
- Remove partial dependencies so every non-key attribute depends on the whole primary key.
- User details depend only on `user_id`; event details depend only on `event_id`; registration details depend on `(event_id, user_id)` / `reg_id`.

## 3NF (Third Normal Form)
- Remove transitive dependencies:
  - `dept_id -> dept_code, dept_name` (moved to **`departments`**)
  - `society_id -> society_name, description, faculty_advisor_id` (moved to **`societies`**)
  - `venue_id -> venue_name, building, capacity` (moved to **`venues`**)

## BCNF (Boyce-Codd Normal Form)
Every non-trivial functional dependency `X -> Y` has `X` as a superkey (candidate key):

| Table | Functional Dependencies | Candidate Key(s) | BCNF? |
| :--- | :--- | :--- | :--- |
| **`departments`** | `dept_id -> dept_code, dept_name` ; `dept_code -> dept_id, dept_name` ; `dept_name -> dept_id, dept_code` | `dept_id`, `dept_code`, `dept_name` | Yes |
| **`users`** | `user_id -> roll_no, full_name, email, password_hash, role, dept_id, created_at` ; `roll_no -> user_id, ...` ; `email -> user_id, ...` | `user_id`, `roll_no`, `email` | Yes |
| **`societies`** | `society_id -> society_name, description, faculty_advisor_id, created_at` ; `society_name -> society_id, ...` | `society_id`, `society_name` | Yes |
| **`venues`** | `venue_id -> venue_name, building, capacity` ; `(venue_name, building) -> venue_id, capacity` | `venue_id`, `(venue_name, building)` | Yes |
| **`events`** | `event_id -> title, description, category, society_id, venue_id, event_date, start_time, end_time, max_seats, available_seats, status, created_by, created_at` | `event_id` | Yes |
| **`registrations`** | `reg_id -> event_id, user_id, reg_date, status, attendance_status` ; `(event_id, user_id) -> reg_id, ...` | `reg_id`, `(event_id, user_id)` | Yes |
| **`registration_audit`** | `audit_id -> reg_id, action, action_ts` *(redundant `event_id` and `user_id` removed so `reg_id` cannot cause a transitive dependency)* | `audit_id` | Yes |
