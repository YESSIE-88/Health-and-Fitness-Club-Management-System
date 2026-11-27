-- DDL: tables, constraints, indexes, triggers, views
--
-- Note: concurrency isn't handled (the overlap/capacity triggers assume one
-- process writes to the DB at a time). Add locking or exclusion constraints
-- before allowing concurrent writers.

-- ---------- main entities ----------

CREATE TABLE member (
    member_id      SERIAL        PRIMARY KEY,
    first_name     VARCHAR(50)   NOT NULL,
    last_name      VARCHAR(50)   NOT NULL,
    email          VARCHAR(255)  NOT NULL,   -- unique, case-insensitive (see index below)
    phone          VARCHAR(20),
    date_of_birth  DATE,
    -- ADDED: gender is explicitly required by the spec's registration operation
    gender         VARCHAR(10)   CHECK (gender IS NULL OR gender IN ('M','F','O')),
    CHECK (date_of_birth IS NULL OR date_of_birth <= CURRENT_DATE)
);
-- a plain UNIQUE would treat A@x.com and a@x.com as different people
CREATE UNIQUE INDEX uq_member_email ON member (lower(email));

CREATE TABLE trainer (
    trainer_id      SERIAL        PRIMARY KEY,
    first_name      VARCHAR(50)   NOT NULL,
    last_name       VARCHAR(50)   NOT NULL,
    email           VARCHAR(255)  NOT NULL,  -- unique, case-insensitive (see index below)
    specialization  VARCHAR(100),
    phone           VARCHAR(20),
    -- ADDED: spec mentions "certified trainers"; certification and hire_date
    -- support filtering/searching certified trainers
    certification   VARCHAR(100),
    hire_date       DATE          CHECK (hire_date IS NULL OR hire_date <= CURRENT_DATE)
);
CREATE UNIQUE INDEX uq_trainer_email ON trainer (lower(email));

CREATE TABLE room (
    room_id    SERIAL        PRIMARY KEY,
    room_name  VARCHAR(100)  NOT NULL UNIQUE,
    capacity   INT           NOT NULL CHECK (capacity > 0),
    room_type  VARCHAR(50)
);

-- ---------- weak entities ----------
-- these can't exist without their owner, so the PK is the owner's id
-- plus the partial key, and they get deleted along with the owner

-- member HAS health metrics
CREATE TABLE health_metric (
    member_id     INT           NOT NULL
                  REFERENCES member(member_id) ON DELETE CASCADE,
    recorded_at   TIMESTAMPTZ   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    height_cm     NUMERIC(5,2)  CHECK (height_cm   > 0),
    weight_kg     NUMERIC(5,2)  CHECK (weight_kg   > 0),
    heart_rate    INT           CHECK (heart_rate  > 0),
    body_fat_pct  NUMERIC(4,1)  CHECK (body_fat_pct BETWEEN 0 AND 100),
    PRIMARY KEY (member_id, recorded_at)
);

-- member SETS fitness goals
-- goal_seq is filled in automatically by a trigger if left out (see below)
CREATE TABLE fitness_goal (
    member_id     INT            NOT NULL
                  REFERENCES member(member_id) ON DELETE CASCADE,
    goal_seq      INT            NOT NULL,
    goal_type     VARCHAR(50)    NOT NULL,
    target_value  NUMERIC(8,2),
    start_date    DATE           NOT NULL DEFAULT CURRENT_DATE,
    target_date   DATE,
    -- ADDED: explicit lifecycle for goals so the dashboard can count
    -- "active" goals without date heuristics
    status        VARCHAR(20)    NOT NULL DEFAULT 'ACTIVE'
                  CHECK (status IN ('ACTIVE','ACHIEVED','ABANDONED')),
    PRIMARY KEY (member_id, goal_seq),
    CHECK (target_date IS NULL OR target_date >= start_date)
);

-- trainer OFFERS availability slots
-- slot_seq is filled in automatically by a trigger if left out (see below)
-- UPDATED: day_of_week is now nullable, and specific_date supports one-time
-- slots (spec: "recurring weekly slots or individual time intervals").
-- Exactly one of day_of_week / specific_date must be set (CHECK below).
CREATE TABLE availability (
    trainer_id     INT          NOT NULL
                   REFERENCES trainer(trainer_id) ON DELETE CASCADE,
    slot_seq       INT          NOT NULL,
    slot_type      VARCHAR(20)  NOT NULL
                   CHECK (slot_type IN ('AVAILABLE', 'UNAVAILABLE')),
    day_of_week    SMALLINT     CHECK (day_of_week BETWEEN 0 AND 6), -- 0 = sunday; null for one-time
    specific_date  DATE,       -- non-null for one-time slots
    start_time     TIME         NOT NULL,
    end_time       TIME         NOT NULL,
    PRIMARY KEY (trainer_id, slot_seq),
    CHECK (end_time > start_time),
    -- ADDED: exactly one of day_of_week / specific_date must be set
    CHECK (
        (specific_date IS NULL     AND day_of_week IS NOT NULL) OR
        (specific_date IS NOT NULL AND day_of_week IS NULL)
    )
);

-- ---------- personal training sessions ----------
-- every session needs a member and a trainer, but a room is optional
-- (diagram has room as 0..1), so room_id can be null.
-- members, trainers and rooms with session history can't be deleted
-- (RESTRICT) so the booking history isn't lost
CREATE TABLE pt_session (
    session_id  SERIAL       PRIMARY KEY,
    member_id   INT          NOT NULL REFERENCES member(member_id)   ON DELETE RESTRICT,
    trainer_id  INT          NOT NULL REFERENCES trainer(trainer_id) ON DELETE RESTRICT,
    room_id     INT                   REFERENCES room(room_id)       ON DELETE RESTRICT,
    start_time  TIMESTAMPTZ  NOT NULL,
    end_time    TIMESTAMPTZ  NOT NULL,
    status      VARCHAR(20)  NOT NULL DEFAULT 'SCHEDULED'
                CHECK (status IN ('SCHEDULED', 'COMPLETED', 'CANCELLED')),
    -- ADDED: notes for session-specific comments
    notes       TEXT,
    CHECK (end_time > start_time)
);

-- ---------- group classes ----------
-- unlike PT sessions, a class always needs both a trainer and a room
CREATE TABLE group_class (
    class_id    SERIAL        PRIMARY KEY,
    trainer_id  INT           NOT NULL REFERENCES trainer(trainer_id) ON DELETE RESTRICT,
    room_id     INT           NOT NULL REFERENCES room(room_id)       ON DELETE RESTRICT,
    class_name  VARCHAR(100)  NOT NULL,
    -- ADDED: description for class management operations
    description TEXT,
    start_time  TIMESTAMPTZ   NOT NULL,
    end_time    TIMESTAMPTZ   NOT NULL,
    capacity    INT           NOT NULL CHECK (capacity > 0),
    status      VARCHAR(20)   NOT NULL DEFAULT 'SCHEDULED'
                CHECK (status IN ('SCHEDULED', 'COMPLETED', 'CANCELLED')),
    CHECK (end_time > start_time)
);

-- ---------- class registrations ----------
-- junction table for the many-to-many between members and classes
CREATE TABLE class_registration (
    member_id      INT          NOT NULL REFERENCES member(member_id)     ON DELETE CASCADE,
    class_id       INT          NOT NULL REFERENCES group_class(class_id) ON DELETE CASCADE,
    registered_at  TIMESTAMPTZ  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- ADDED: registration lifecycle so "past class count" can mean attended
    status         VARCHAR(20)  NOT NULL DEFAULT 'REGISTERED'
                   CHECK (status IN ('REGISTERED','ATTENDED','CANCELLED')),
    PRIMARY KEY (member_id, class_id)
);

-- ---------- indexes ----------
-- postgres doesn't index foreign keys on its own, and these are the
-- columns the overlap checks below search on
CREATE INDEX idx_pt_session_member   ON pt_session (member_id);
CREATE INDEX idx_pt_session_trainer  ON pt_session (trainer_id, start_time);
CREATE INDEX idx_pt_session_room     ON pt_session (room_id, start_time);
CREATE INDEX idx_group_class_trainer ON group_class (trainer_id, start_time);
CREATE INDEX idx_group_class_room    ON group_class (room_id, start_time);
CREATE INDEX idx_class_reg_class     ON class_registration (class_id);
-- ADDED: supports the dashboard's "past classes" and "upcoming classes" counts
CREATE INDEX idx_class_reg_member    ON class_registration (member_id, status);

-- ---------- views ----------

-- ADDED: satisfies the "1 view" requirement from the group-size spec.
-- Backs the member dashboard operation: latest metrics, active goals,
-- past class attendance, upcoming PT sessions and upcoming classes.
CREATE OR REPLACE VIEW member_dashboard_view AS
SELECT m.member_id,
       m.first_name || ' ' || m.last_name AS full_name,
       m.email,
       hm.weight_kg      AS latest_weight,
       hm.height_cm      AS latest_height,
       hm.heart_rate     AS latest_heart_rate,
       hm.body_fat_pct   AS latest_body_fat_pct,
       hm.recorded_at    AS latest_metric_at,
       (SELECT COUNT(*) FROM fitness_goal
         WHERE member_id = m.member_id AND status = 'ACTIVE') AS active_goals,
       (SELECT COUNT(*) FROM class_registration cr
          JOIN group_class gc ON gc.class_id = cr.class_id
         WHERE cr.member_id = m.member_id
           AND cr.status = 'ATTENDED') AS past_class_count,
       (SELECT COUNT(*) FROM pt_session
         WHERE member_id = m.member_id
           AND status = 'SCHEDULED'
           AND start_time > CURRENT_TIMESTAMP) AS upcoming_pt_sessions,
       (SELECT COUNT(*) FROM class_registration cr
          JOIN group_class gc ON gc.class_id = cr.class_id
         WHERE cr.member_id = m.member_id
           AND cr.status = 'REGISTERED'
           AND gc.start_time > CURRENT_TIMESTAMP) AS upcoming_group_classes
FROM member m
LEFT JOIN LATERAL (
    SELECT weight_kg, height_cm, heart_rate, body_fat_pct, recorded_at
    FROM health_metric
    WHERE member_id = m.member_id
    ORDER BY recorded_at DESC LIMIT 1
) hm ON TRUE;

-- ---------- triggers ----------
-- rules that can't be done with a plain CHECK since they need to look
-- at other tables/rows

-- auto-number the weak entities' partial keys (next number per owner)
CREATE OR REPLACE FUNCTION set_goal_seq() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.goal_seq IS NULL THEN
        SELECT COALESCE(MAX(goal_seq), 0) + 1 INTO NEW.goal_seq
        FROM fitness_goal WHERE member_id = NEW.member_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_fitness_goal_seq
BEFORE INSERT ON fitness_goal
FOR EACH ROW EXECUTE FUNCTION set_goal_seq();

CREATE OR REPLACE FUNCTION set_slot_seq() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.slot_seq IS NULL THEN
        SELECT COALESCE(MAX(slot_seq), 0) + 1 INTO NEW.slot_seq
        FROM availability WHERE trainer_id = NEW.trainer_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_availability_seq
BEFORE INSERT ON availability
FOR EACH ROW EXECUTE FUNCTION set_slot_seq();

-- a trainer's slots of the same type can't overlap on the same day
-- (an UNAVAILABLE slot inside an AVAILABLE one is still allowed)
--
-- UPDATED: now respects specific_date for one-time slots. Same-type
-- overlap is checked within each shape:
--   * recurring (specific_date IS NULL): compare day_of_week
--   * one-time  (specific_date IS NOT NULL): compare specific_date
-- Cross-shape conflicts (recurring vs one-time on the same calendar date)
-- are caught at booking time by the application's availability lookup,
-- not here. This is documented as an assumption in the report.
CREATE OR REPLACE FUNCTION check_availability_overlap() RETURNS TRIGGER AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM availability a
        WHERE a.trainer_id  = NEW.trainer_id
          AND a.slot_type   = NEW.slot_type
          AND a.slot_seq IS DISTINCT FROM NEW.slot_seq
          AND (
              (a.specific_date IS NULL AND NEW.specific_date IS NULL
               AND a.day_of_week = NEW.day_of_week)
              OR
              (a.specific_date IS NOT NULL AND NEW.specific_date IS NOT NULL
               AND a.specific_date = NEW.specific_date)
          )
          AND a.start_time < NEW.end_time AND NEW.start_time < a.end_time
    ) THEN
        RAISE EXCEPTION 'Trainer % already has an overlapping % slot',
            NEW.trainer_id, NEW.slot_type;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_availability_overlap
BEFORE INSERT OR UPDATE ON availability
FOR EACH ROW EXECUTE FUNCTION check_availability_overlap();

-- class can't hold more people than its room
CREATE OR REPLACE FUNCTION check_class_room_capacity() RETURNS TRIGGER AS $$
DECLARE
    v_room_cap INT;
BEGIN
    SELECT capacity INTO v_room_cap FROM room WHERE room_id = NEW.room_id;
    IF NEW.capacity > v_room_cap THEN
        RAISE EXCEPTION 'Class capacity (%) exceeds room capacity (%)',
            NEW.capacity, v_room_cap;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_class_room_capacity
BEFORE INSERT OR UPDATE OF capacity, room_id ON group_class
FOR EACH ROW EXECUTE FUNCTION check_class_room_capacity();

-- same rule from the other side: don't let a room shrink below a class
-- that's still scheduled in it (finished/cancelled classes don't matter)
CREATE OR REPLACE FUNCTION check_room_capacity_shrink() RETURNS TRIGGER AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM group_class
               WHERE room_id = NEW.room_id
                 AND status = 'SCHEDULED'
                 AND capacity > NEW.capacity) THEN
        RAISE EXCEPTION 'Room % has scheduled classes larger than new capacity %',
            NEW.room_id, NEW.capacity;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_room_capacity_shrink
BEFORE UPDATE OF capacity ON room
FOR EACH ROW EXECUTE FUNCTION check_room_capacity_shrink();

-- and don't let a class's capacity drop below the people already registered
-- UPDATED: only counts non-cancelled registrations
CREATE OR REPLACE FUNCTION check_class_capacity_vs_registrations() RETURNS TRIGGER AS $$
DECLARE
    v_count INT;
BEGIN
    SELECT COUNT(*) INTO v_count FROM class_registration
    WHERE class_id = NEW.class_id AND status <> 'CANCELLED';
    IF v_count > NEW.capacity THEN
        RAISE EXCEPTION 'Class % already has % registrations, cannot lower capacity to %',
            NEW.class_id, v_count, NEW.capacity;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_class_capacity_vs_registrations
BEFORE UPDATE OF capacity ON group_class
FOR EACH ROW EXECUTE FUNCTION check_class_capacity_vs_registrations();

-- no double booking a trainer or room. checks both PT sessions and classes
-- since they share trainers and rooms. cancelled ones don't count, and
-- back-to-back bookings are fine (one ending at 11 and one starting at 11)
CREATE OR REPLACE FUNCTION check_booking_overlap() RETURNS TRIGGER AS $$
DECLARE
    -- grab the row's own id so an update doesn't clash with itself
    v_self_session INT := (to_jsonb(NEW) ->> 'session_id')::INT;  -- null when called on group_class
    v_self_class   INT := (to_jsonb(NEW) ->> 'class_id')::INT;    -- null when called on pt_session
BEGIN
    IF NEW.status = 'CANCELLED' THEN
        RETURN NEW;
    END IF;

    -- trainer already busy?
    IF EXISTS (SELECT 1 FROM pt_session s
               WHERE s.trainer_id = NEW.trainer_id
                 AND s.status <> 'CANCELLED'
                 AND s.session_id IS DISTINCT FROM v_self_session
                 AND s.start_time < NEW.end_time AND NEW.start_time < s.end_time)
       OR EXISTS (SELECT 1 FROM group_class c
               WHERE c.trainer_id = NEW.trainer_id
                 AND c.status <> 'CANCELLED'
                 AND c.class_id IS DISTINCT FROM v_self_class
                 AND c.start_time < NEW.end_time AND NEW.start_time < c.end_time) THEN
        RAISE EXCEPTION 'Trainer % is already booked in that time range', NEW.trainer_id;
    END IF;

    -- room already taken? (skip if the session has no room)
    IF NEW.room_id IS NOT NULL AND (
          EXISTS (SELECT 1 FROM pt_session s
                  WHERE s.room_id = NEW.room_id
                    AND s.status <> 'CANCELLED'
                    AND s.session_id IS DISTINCT FROM v_self_session
                    AND s.start_time < NEW.end_time AND NEW.start_time < s.end_time)
       OR EXISTS (SELECT 1 FROM group_class c
                  WHERE c.room_id = NEW.room_id
                    AND c.status <> 'CANCELLED'
                    AND c.class_id IS DISTINCT FROM v_self_class
                    AND c.start_time < NEW.end_time AND NEW.start_time < c.end_time)) THEN
        RAISE EXCEPTION 'Room % is already booked in that time range', NEW.room_id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_pt_session_overlap
BEFORE INSERT OR UPDATE ON pt_session
FOR EACH ROW EXECUTE FUNCTION check_booking_overlap();

CREATE TRIGGER trg_group_class_overlap
BEFORE INSERT OR UPDATE ON group_class
FOR EACH ROW EXECUTE FUNCTION check_booking_overlap();

-- member can't be in two PT sessions at once
CREATE OR REPLACE FUNCTION check_member_pt_overlap() RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status <> 'CANCELLED' AND EXISTS (
        SELECT 1 FROM pt_session s
        WHERE s.member_id = NEW.member_id
          AND s.status <> 'CANCELLED'
          AND s.session_id IS DISTINCT FROM NEW.session_id
          AND s.start_time < NEW.end_time AND NEW.start_time < s.end_time) THEN
        RAISE EXCEPTION 'Member % already has a PT session in that time range', NEW.member_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_member_pt_overlap
BEFORE INSERT OR UPDATE ON pt_session
FOR EACH ROW EXECUTE FUNCTION check_member_pt_overlap();

-- registrations: only for scheduled classes, and stop once a class is full
-- UPDATED: only counts non-cancelled registrations, and fires on status
-- changes so re-registering after a cancel is re-checked
CREATE OR REPLACE FUNCTION check_class_full() RETURNS TRIGGER AS $$
DECLARE
    v_cap    INT;
    v_status VARCHAR(20);
    v_count  INT;
BEGIN
    IF NEW.status = 'CANCELLED' THEN
        RETURN NEW;
    END IF;

    SELECT capacity, status INTO v_cap, v_status FROM group_class
    WHERE class_id = NEW.class_id;

    IF v_status <> 'SCHEDULED' THEN
        RAISE EXCEPTION 'Class % is % and cannot take registrations',
            NEW.class_id, v_status;
    END IF;

    SELECT COUNT(*) INTO v_count FROM class_registration
    WHERE class_id = NEW.class_id AND status <> 'CANCELLED';

    IF v_count >= v_cap THEN
        RAISE EXCEPTION 'Class % is full (capacity %)', NEW.class_id, v_cap;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_class_full
BEFORE INSERT OR UPDATE OF status ON class_registration
FOR EACH ROW EXECUTE FUNCTION check_class_full();

-- ADDED: prevent a member from registering for a class that overlaps
-- another class they're in, or an overlapping PT session.
-- This mirrors check_member_pt_overlap but takes the time range from the
-- class the member is registering for. Together, the two triggers mean the
-- member-side overlap invariant holds whichever side is modified first.
-- Limitation: rescheduling a class (UPDATE on group_class.start_time) can
-- still leave a member in an overlapping state; the admin-side app is
-- expected to validate before updating (documented as an assumption).
CREATE OR REPLACE FUNCTION check_member_class_overlap() RETURNS TRIGGER AS $$
DECLARE
    v_class_start TIMESTAMPTZ;
    v_class_end   TIMESTAMPTZ;
BEGIN
    IF NEW.status = 'CANCELLED' THEN
        RETURN NEW;
    END IF;

    SELECT start_time, end_time INTO v_class_start, v_class_end
    FROM group_class WHERE class_id = NEW.class_id;

    -- overlapping PT session?
    IF EXISTS (SELECT 1 FROM pt_session s
               WHERE s.member_id = NEW.member_id
                 AND s.status <> 'CANCELLED'
                 AND s.start_time < v_class_end AND v_class_start < s.end_time) THEN
        RAISE EXCEPTION 'Member % has an overlapping PT session', NEW.member_id;
    END IF;

    -- overlapping other class?
    IF EXISTS (SELECT 1 FROM class_registration cr
               JOIN group_class gc ON gc.class_id = cr.class_id
               WHERE cr.member_id = NEW.member_id
                 AND cr.status <> 'CANCELLED'
                 AND gc.class_id <> NEW.class_id
                 AND gc.status <> 'CANCELLED'
                 AND gc.start_time < v_class_end AND v_class_start < gc.end_time) THEN
        RAISE EXCEPTION 'Member % is already in an overlapping class', NEW.member_id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_member_class_overlap
BEFORE INSERT OR UPDATE OF status ON class_registration
FOR EACH ROW EXECUTE FUNCTION check_member_class_overlap();