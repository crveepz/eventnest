-- =====================================================================
-- EventNest — SSUET Campus Event Portal (MySQL 8.0+)
-- Course: Database Management Systems (CCA Project)
-- Covers: DDL, BCNF, PK/FK, CHECK, UNIQUE, Views, Stored Procedures,
--         Triggers, DCL (Roles/GRANT/REVOKE), TCL (COMMIT/ROLLBACK)
-- =====================================================================

DROP DATABASE IF EXISTS eventnest_db;
CREATE DATABASE eventnest_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;
USE eventnest_db;

-- ---------------------------------------------------------------------
-- 1. TABLES (Normalized to BCNF)
-- ---------------------------------------------------------------------

CREATE TABLE departments (
    dept_id      INT AUTO_INCREMENT PRIMARY KEY,
    dept_code    VARCHAR(10)  NOT NULL UNIQUE,
    dept_name    VARCHAR(100) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE users (
    user_id       INT AUTO_INCREMENT PRIMARY KEY,
    roll_no       VARCHAR(25)  UNIQUE,
    full_name     VARCHAR(100) NOT NULL,
    email         VARCHAR(120) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    role          ENUM('student', 'organizer', 'admin') NOT NULL DEFAULT 'student',
    dept_id       INT NOT NULL,
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_users_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE societies (
    society_id         INT AUTO_INCREMENT PRIMARY KEY,
    society_name       VARCHAR(100) NOT NULL UNIQUE,
    description        TEXT,
    faculty_advisor_id INT,
    created_at         TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_societies_advisor
        FOREIGN KEY (faculty_advisor_id) REFERENCES users(user_id)
        ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE venues (
    venue_id    INT AUTO_INCREMENT PRIMARY KEY,
    venue_name  VARCHAR(100) NOT NULL,
    building    VARCHAR(100) NOT NULL,
    capacity    INT NOT NULL CHECK (capacity > 0),
    CONSTRAINT uq_venue_building UNIQUE (venue_name, building)
) ENGINE=InnoDB;

CREATE TABLE events (
    event_id        INT AUTO_INCREMENT PRIMARY KEY,
    title           VARCHAR(150) NOT NULL,
    description     TEXT,
    category        ENUM('Esports', 'Sports', 'Tech', 'Culture', 'Talks') NOT NULL,
    society_id      INT NOT NULL,
    venue_id        INT NOT NULL,
    event_date      DATE NOT NULL,
    start_time      TIME NOT NULL,
    end_time        TIME NOT NULL,
    max_seats       INT NOT NULL CHECK (max_seats > 0),
    available_seats INT NOT NULL CHECK (available_seats >= 0),
    status          ENUM('Scheduled', 'Ongoing', 'Completed', 'Cancelled') NOT NULL DEFAULT 'Scheduled',
    created_by      INT,
    created_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_event_time CHECK (end_time > start_time),
    CONSTRAINT chk_seats_range CHECK (available_seats <= max_seats),
    CONSTRAINT fk_events_society
        FOREIGN KEY (society_id) REFERENCES societies(society_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_events_venue
        FOREIGN KEY (venue_id) REFERENCES venues(venue_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_events_creator
        FOREIGN KEY (created_by) REFERENCES users(user_id)
        ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE registrations (
    reg_id            INT AUTO_INCREMENT PRIMARY KEY,
    event_id          INT NOT NULL,
    user_id           INT NOT NULL,
    reg_date          TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status            ENUM('Confirmed', 'Cancelled') NOT NULL DEFAULT 'Confirmed',
    attendance_status ENUM('Pending', 'Present', 'Absent') NOT NULL DEFAULT 'Pending',
    CONSTRAINT uq_event_user UNIQUE (event_id, user_id),
    CONSTRAINT fk_reg_event
        FOREIGN KEY (event_id) REFERENCES events(event_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_reg_user
        FOREIGN KEY (user_id) REFERENCES users(user_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

-- Strictly BCNF: reg_id references registrations(reg_id), no redundant event_id/user_id
CREATE TABLE registration_audit (
    audit_id   INT AUTO_INCREMENT PRIMARY KEY,
    reg_id     INT NOT NULL,
    action     ENUM('INSERT', 'RE_REGISTER', 'CANCEL', 'ATTENDANCE_UPDATE') NOT NULL,
    action_ts  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_audit_reg
        FOREIGN KEY (reg_id) REFERENCES registrations(reg_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE INDEX idx_events_date_venue ON events (event_date, venue_id);
CREATE INDEX idx_reg_status ON registrations (event_id, status);

-- ---------------------------------------------------------------------
-- 2. VIEWS
-- ---------------------------------------------------------------------

CREATE OR REPLACE VIEW vw_upcoming_events AS
SELECT
    e.event_id,
    e.title,
    e.description,
    e.category,
    s.society_name,
    v.venue_name,
    v.building,
    e.event_date,
    e.start_time,
    e.end_time,
    e.max_seats,
    e.available_seats,
    e.status
FROM events e
JOIN societies s ON e.society_id = s.society_id
JOIN venues    v ON e.venue_id = v.venue_id
WHERE e.status = 'Scheduled'
ORDER BY e.event_date ASC, e.start_time ASC;

CREATE OR REPLACE VIEW vw_event_attendance_summary AS
SELECT
    e.event_id,
    e.title,
    e.category,
    s.society_name,
    e.max_seats,
    COUNT(CASE WHEN r.status = 'Confirmed' THEN 1 END) AS confirmed_count,
    COUNT(CASE WHEN r.status = 'Cancelled' THEN 1 END) AS cancelled_count,
    COUNT(CASE WHEN r.attendance_status = 'Present' THEN 1 END) AS present_count,
    ROUND(
        (COUNT(CASE WHEN r.status = 'Confirmed' THEN 1 END) / e.max_seats) * 100,
        2
    ) AS fill_rate_pct
FROM events e
JOIN societies s ON e.society_id = s.society_id
LEFT JOIN registrations r ON e.event_id = r.event_id
GROUP BY e.event_id, e.title, e.category, s.society_name, e.max_seats;

-- ---------------------------------------------------------------------
-- 3. TRIGGERS
-- ---------------------------------------------------------------------

DELIMITER $$

CREATE TRIGGER trg_events_before_insert
BEFORE INSERT ON events
FOR EACH ROW
BEGIN
    DECLARE v_cap INT;
    DECLARE v_clashes INT;

    SELECT capacity INTO v_cap FROM venues WHERE venue_id = NEW.venue_id;
    IF NEW.max_seats > v_cap THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Event max_seats exceeds selected venue capacity.';
    END IF;

    SELECT COUNT(*) INTO v_clashes
    FROM events
    WHERE venue_id = NEW.venue_id
      AND event_date = NEW.event_date
      AND status <> 'Cancelled'
      AND (NEW.start_time < end_time AND NEW.end_time > start_time);

    IF v_clashes > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Venue clash detected: overlapping event exists in this time slot.';
    END IF;
END$$

CREATE TRIGGER trg_prevent_overbooking
BEFORE INSERT ON registrations
FOR EACH ROW
BEGIN
    DECLARE v_avail INT;
    DECLARE v_status VARCHAR(20);

    IF NEW.status = 'Confirmed' THEN
        SELECT available_seats, status
          INTO v_avail, v_status
        FROM events
        WHERE event_id = NEW.event_id;

        IF v_status <> 'Scheduled' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Registration closed: event is not in Scheduled status.';
        END IF;

        IF v_avail <= 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Event is full: no available seats remaining.';
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_reg_after_insert
AFTER INSERT ON registrations
FOR EACH ROW
BEGIN
    IF NEW.status = 'Confirmed' THEN
        UPDATE events
        SET available_seats = available_seats - 1
        WHERE event_id = NEW.event_id;
    END IF;

    INSERT INTO registration_audit (reg_id, action)
    VALUES (NEW.reg_id, 'INSERT');
END$$

CREATE TRIGGER trg_reg_after_update
AFTER UPDATE ON registrations
FOR EACH ROW
BEGIN
    IF OLD.status = 'Confirmed' AND NEW.status = 'Cancelled' THEN
        UPDATE events
        SET available_seats = available_seats + 1
        WHERE event_id = NEW.event_id;

        INSERT INTO registration_audit (reg_id, action)
        VALUES (NEW.reg_id, 'CANCEL');
    ELSEIF OLD.status = 'Cancelled' AND NEW.status = 'Confirmed' THEN
        UPDATE events
        SET available_seats = available_seats - 1
        WHERE event_id = NEW.event_id;

        INSERT INTO registration_audit (reg_id, action)
        VALUES (NEW.reg_id, 'RE_REGISTER');
    ELSEIF OLD.attendance_status <> NEW.attendance_status THEN
        INSERT INTO registration_audit (reg_id, action)
        VALUES (NEW.reg_id, 'ATTENDANCE_UPDATE');
    END IF;
END$$

-- ---------------------------------------------------------------------
-- 4. STORED PROCEDURES (with TCL)
-- ---------------------------------------------------------------------

CREATE PROCEDURE sp_register_student(
    IN  p_event_id INT,
    IN  p_user_id  INT,
    OUT p_message  VARCHAR(255)
)
BEGIN
    DECLARE v_status VARCHAR(20) DEFAULT NULL;
    DECLARE v_avail  INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_message = 'Registration failed and was rolled back due to a database error or constraint violation.';
    END;

    START TRANSACTION;

    SELECT available_seats INTO v_avail
    FROM events
    WHERE event_id = p_event_id
    FOR UPDATE;

    SELECT status INTO v_status
    FROM registrations
    WHERE event_id = p_event_id AND user_id = p_user_id
    LIMIT 1;

    IF v_status = 'Confirmed' THEN
        ROLLBACK;
        SET p_message = 'You are already registered for this event.';
    ELSEIF v_avail <= 0 THEN
        ROLLBACK;
        SET p_message = 'No spots left for this event.';
    ELSEIF v_status = 'Cancelled' THEN
        -- Allow re-registration after a previous cancellation
        UPDATE registrations
        SET status = 'Confirmed', reg_date = CURRENT_TIMESTAMP
        WHERE event_id = p_event_id AND user_id = p_user_id;
        COMMIT;
        SET p_message = 'Re-registration confirmed!';
    ELSE
        INSERT INTO registrations (event_id, user_id, status)
        VALUES (p_event_id, p_user_id, 'Confirmed');
        COMMIT;
        SET p_message = 'Registration confirmed!';
    END IF;
END$$

CREATE PROCEDURE sp_cancel_registration(
    IN  p_event_id INT,
    IN  p_user_id  INT,
    OUT p_message  VARCHAR(255)
)
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_message = 'Cancellation failed and was rolled back.';
    END;

    START TRANSACTION;

    UPDATE registrations
    SET status = 'Cancelled'
    WHERE event_id = p_event_id AND user_id = p_user_id AND status = 'Confirmed';

    IF ROW_COUNT() = 0 THEN
        ROLLBACK;
        SET p_message = 'No active registration found to cancel.';
    ELSE
        COMMIT;
        SET p_message = 'Registration cancelled and spot released.';
    END IF;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- 5. DCL (Roles, GRANT, REVOKE)
-- ---------------------------------------------------------------------

CREATE ROLE IF NOT EXISTS 'role_student', 'role_organizer', 'role_admin';

GRANT SELECT ON eventnest_db.vw_upcoming_events TO 'role_student';
GRANT EXECUTE ON PROCEDURE eventnest_db.sp_register_student TO 'role_student';
GRANT EXECUTE ON PROCEDURE eventnest_db.sp_cancel_registration TO 'role_student';

GRANT SELECT, INSERT, UPDATE ON eventnest_db.events TO 'role_organizer';
GRANT SELECT, UPDATE ON eventnest_db.registrations TO 'role_organizer';
GRANT SELECT ON eventnest_db.vw_event_attendance_summary TO 'role_organizer';
GRANT SELECT ON eventnest_db.venues TO 'role_organizer';
GRANT DELETE ON eventnest_db.events TO 'role_organizer';
REVOKE DELETE ON eventnest_db.events FROM 'role_organizer';

GRANT ALL PRIVILEGES ON eventnest_db.* TO 'role_admin' WITH GRANT OPTION;

CREATE USER IF NOT EXISTS 'student_user'@'localhost'   IDENTIFIED BY 'Student@2026!';
CREATE USER IF NOT EXISTS 'organizer_user'@'localhost' IDENTIFIED BY 'Organizer@2026!';
CREATE USER IF NOT EXISTS 'admin_user'@'localhost'     IDENTIFIED BY 'Admin@2026!';

GRANT 'role_student'   TO 'student_user'@'localhost';
GRANT 'role_organizer' TO 'organizer_user'@'localhost';
GRANT 'role_admin'     TO 'admin_user'@'localhost';

-- Activate default roles automatically when demo users log in
SET DEFAULT ROLE ALL TO
    'student_user'@'localhost',
    'organizer_user'@'localhost',
    'admin_user'@'localhost';
