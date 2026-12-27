-- =====================================================================
-- EventNest — Realistic Campus Sample Data & Queries (demo.sql)
-- =====================================================================
USE eventnest_db;

INSERT INTO departments (dept_code, dept_name) VALUES
('CYS', 'Cyber Security'),
('SE',  'Software Engineering'),
('CS',  'Computer Science'),
('EE',  'Electrical Engineering');

INSERT INTO users (roll_no, full_name, email, password_hash, role, dept_id) VALUES
('2026S-BCYS-016', 'Ayesha Faisal',  'ayesha.faisal@ssuet.edu.pk',  'pbkdf2:demo_hash_1', 'admin',     1),
('2023F-BCS-023',  'Ashhad Ahmed',   'ashhad.ahmed@ssuet.edu.pk',   'pbkdf2:demo_hash_2', 'organizer', 3),
('2026S-BCYS-028', 'Soban Ahmed',    'soban.ahmed@ssuet.edu.pk',    'pbkdf2:demo_hash_3', 'student',   1),
('2026S-BSE-011',  'Areeba Khan',    'areeba.khan@ssuet.edu.pk',    'pbkdf2:demo_hash_4', 'student',   2),
('2026S-BCS-045',  'Zainab Tariq',   'zainab.tariq@ssuet.edu.pk',   'pbkdf2:demo_hash_5', 'student',   3),
('2026S-BEE-009',  'Hamza Siddiqui', 'hamza.siddiqui@ssuet.edu.pk', 'pbkdf2:demo_hash_6', 'student',   4);

INSERT INTO societies (society_name, description, faculty_advisor_id) VALUES
('SSUET Esports Club', 'LAN tournaments, Valorant scrims, and gaming nights.', 2),
('Sports Directorate', 'Inter-department badminton, futsal, cricket, and table tennis.', 1),
('CyberSec Society',   'Hands-on workshops, CTFs, and security meetups.', 1),
('Cultural Society',   'Annual qawwali nights, open mics, and food festivals.', 2);

INSERT INTO venues (venue_name, building, capacity) VALUES
('Main Auditorium',  'Block A', 300),
('Sports Complex',   'Ground Floor', 120),
('Indoor Court 2',   'Sports Wing', 60),
('Cyber Lab 1',      'Block D', 40),
('Student Quadrangle', 'Central Courtyard', 400);

INSERT INTO events (title, description, category, society_id, venue_id, event_date, start_time, end_time, max_seats, available_seats, status, created_by) VALUES
('Valorant Tournament (5v5)',
 'Knockout LAN bracket featuring 16 campus squads. Bring your own mouse and headset; prize pool for top 3 teams.',
 'Esports', 1, 4, '2026-12-30', '10:00:00', '17:00:00', 40, 40, 'Scheduled', 2),

('Inter-Dept Badminton Match',
 'Singles and doubles badminton matches between CS, SE, CYS, and EE departments. Rackets available on desk.',
 'Sports', 2, 3, '2027-01-03', '14:00:00', '18:00:00', 32, 32, 'Scheduled', 2),

('Winter Qawwali Night',
 'Evening acoustic qawwali performance with chai stalls and open seating under the stars.',
 'Culture', 4, 5, '2027-01-08', '18:30:00', '22:00:00', 250, 250, 'Scheduled', 1),

('Futsal League - Group Stage',
 'Fast-paced 7-a-side inter-batch futsal fixtures on the main turf. Entry includes team jerseys and refreshments.',
 'Sports', 2, 2, '2027-01-11', '09:30:00', '13:30:00', 80, 80, 'Scheduled', 2),

('Linux & Capture The Flag Lab',
 'Beginner-friendly CTF solving web, crypto, and forensics challenges in teams of two.',
 'Tech', 3, 4, '2027-01-14', '11:00:00', '14:00:00', 36, 36, 'Scheduled', 1),

('Alumni Career Coffee Chat',
 'Casual Q&A with recent SSUET graduates working in software engineering, cloud, and cybersecurity.',
 'Talks', 3, 1, '2027-01-18', '15:00:00', '17:00:00', 120, 120, 'Scheduled', 1);

-- Seed registrations using stored procedure (tests triggers + TCL)
CALL sp_register_student(1, 3, @m1);
CALL sp_register_student(1, 4, @m2);
CALL sp_register_student(1, 5, @m3);
CALL sp_register_student(2, 4, @m4);
CALL sp_register_student(2, 6, @m5);
CALL sp_register_student(3, 3, @m6);
CALL sp_register_student(3, 5, @m7);
CALL sp_register_student(4, 6, @m8);

-- Multi-table JOIN report
SELECT
    e.event_id,
    e.title AS event_title,
    e.category,
    s.society_name,
    CONCAT(v.venue_name, ' (', v.building, ')') AS venue,
    e.event_date,
    e.max_seats,
    COUNT(CASE WHEN r.status = 'Confirmed' THEN 1 END) AS registered
FROM events e
JOIN societies s ON e.society_id = s.society_id
JOIN venues    v ON e.venue_id = v.venue_id
LEFT JOIN registrations r ON e.event_id = r.event_id
GROUP BY e.event_id, e.title, e.category, s.society_name, v.venue_name, v.building, e.event_date, e.max_seats
ORDER BY registered DESC;

-- Subquery 1: Events with confirmed registrations above average
SELECT event_id, title, category
FROM events
WHERE event_id IN (
    SELECT event_id
    FROM registrations
    WHERE status = 'Confirmed'
    GROUP BY event_id
    HAVING COUNT(*) > (
        SELECT AVG(cnt)
        FROM (
            SELECT COUNT(*) AS cnt
            FROM registrations
            WHERE status = 'Confirmed'
            GROUP BY event_id
        ) AS sub
    )
);

-- Subquery 2: Students who have not registered for any event
SELECT user_id, roll_no, full_name, email
FROM users
WHERE role = 'student'
  AND user_id NOT IN (SELECT DISTINCT user_id FROM registrations);

-- TCL demo (rollback test)
START TRANSACTION;
DELETE FROM registrations WHERE event_id = 1 AND user_id = 5;
SELECT COUNT(*) AS inside_tx_count FROM registrations WHERE event_id = 1;
ROLLBACK;
SELECT COUNT(*) AS after_rollback_count FROM registrations WHERE event_id = 1;

-- Plain DML UPDATE examples
UPDATE registrations
SET attendance_status = 'Present'
WHERE event_id = 1 AND user_id = 3;

UPDATE events
SET description = CONCAT(description, ' Registration closes 1 day before event.')
WHERE event_id = 1;

-- Re-registration test (cancel then re-register)
CALL sp_cancel_registration(1, 5, @cancel_msg);
SELECT @cancel_msg AS cancel_result;
CALL sp_register_student(1, 5, @rereg_msg);
SELECT @rereg_msg AS reregister_result;

-- Audit log joined with registrations (proves BCNF lookup)
SELECT a.audit_id, a.reg_id, r.event_id, r.user_id, a.action, a.action_ts
FROM registration_audit a
JOIN registrations r ON a.reg_id = r.reg_id
ORDER BY a.audit_id;

-- DCL Verification Commands (run each in a separate MySQL login session):
-- mysql -u student_user -p   (Password: Student@2026!)  -> SELECT * FROM eventnest_db.vw_upcoming_events; (Allowed)
-- mysql -u organizer_user -p (Password: Organizer@2026!) -> DELETE FROM eventnest_db.events WHERE event_id = 6; (Denied: REVOKE DELETE)
-- mysql -u admin_user -p     (Password: Admin@2026!)    -> SHOW GRANTS; (Full access)
