-- DDL: tables, constraints, view, trigger, index

-- ---------- main entities ----------

CREATE TABLE member (
    member_id      SERIAL        PRIMARY KEY,
    first_name     VARCHAR(50)   NOT NULL,
    last_name      VARCHAR(50)   NOT NULL,
    email          VARCHAR(255)  NOT NULL UNIQUE,
    phone          VARCHAR(20),
    date_of_birth  DATE,
    CHECK (date_of_birth IS NULL OR date_of_birth <= CURRENT_DATE)
);

CREATE TABLE trainer (
    trainer_id      SERIAL        PRIMARY KEY,
    first_name      VARCHAR(50)   NOT NULL,
    last_name       VARCHAR(50)   NOT NULL,
    email           VARCHAR(255)  NOT NULL UNIQUE,
    specialization  VARCHAR(100),
    phone           VARCHAR(20)
);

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
    recorded_at   TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    height_cm     NUMERIC(5,2)  CHECK (height_cm   > 0),
    weight_kg     NUMERIC(5,2)  CHECK (weight_kg   > 0),
    heart_rate    INT           CHECK (heart_rate  > 0),
    body_fat_pct  NUMERIC(4,1)  CHECK (body_fat_pct BETWEEN 0 AND 100),
    PRIMARY KEY (member_id, recorded_at)
);

-- member SETS fitness goals
CREATE TABLE fitness_goal (
    member_id     INT            NOT NULL
                  REFERENCES member(member_id) ON DELETE CASCADE,
    goal_seq      INT            NOT NULL,
    goal_type     VARCHAR(50)    NOT NULL,
    target_value  NUMERIC(8,2),
    start_date    DATE           NOT NULL DEFAULT CURRENT_DATE,
    target_date   DATE,
    PRIMARY KEY (member_id, goal_seq),
    CHECK (target_date IS NULL OR target_date >= start_date)
);

-- trainer OFFERS availability slots
CREATE TABLE availability (
    trainer_id   INT          NOT NULL
                 REFERENCES trainer(trainer_id) ON DELETE CASCADE,
    slot_seq     INT          NOT NULL,
    slot_type    VARCHAR(20)  NOT NULL,          -- TODO: decide on allowed values
    day_of_week  SMALLINT     NOT NULL CHECK (day_of_week BETWEEN 0 AND 6), -- 0 = sunday
    start_time   TIME         NOT NULL,
    end_time     TIME         NOT NULL,
    PRIMARY KEY (trainer_id, slot_seq),
    CHECK (end_time > start_time)
);

-- ---------- personal training sessions ----------
-- every session needs a member and a trainer, but a room is optional
-- (diagram has room as 0..1), so room_id can be null
CREATE TABLE pt_session (
    session_id  SERIAL       PRIMARY KEY,
    member_id   INT          NOT NULL REFERENCES member(member_id)   ON DELETE CASCADE,
    trainer_id  INT          NOT NULL REFERENCES trainer(trainer_id) ON DELETE RESTRICT,
    room_id     INT                   REFERENCES room(room_id)       ON DELETE SET NULL,
    start_time  TIMESTAMP    NOT NULL,
    end_time    TIMESTAMP    NOT NULL,
    status      VARCHAR(20)  NOT NULL DEFAULT 'SCHEDULED'
                CHECK (status IN ('SCHEDULED', 'COMPLETED', 'CANCELLED')),
    CHECK (end_time > start_time)
);

-- ---------- group classes ----------
-- unlike PT sessions, a class always needs both a trainer and a room
CREATE TABLE group_class (
    class_id    SERIAL        PRIMARY KEY,
    trainer_id  INT           NOT NULL REFERENCES trainer(trainer_id) ON DELETE RESTRICT,
    room_id     INT           NOT NULL REFERENCES room(room_id)       ON DELETE RESTRICT,
    class_name  VARCHAR(100)  NOT NULL,
    start_time  TIMESTAMP     NOT NULL,
    end_time    TIMESTAMP     NOT NULL,
    capacity    INT           NOT NULL CHECK (capacity > 0),
    status      VARCHAR(20)   NOT NULL DEFAULT 'SCHEDULED'
                CHECK (status IN ('SCHEDULED', 'COMPLETED', 'CANCELLED')),
    CHECK (end_time > start_time)
);

-- ---------- class registrations ----------
-- junction table for the many-to-many between members and classes
CREATE TABLE class_registration (
    member_id      INT        NOT NULL REFERENCES member(member_id)     ON DELETE CASCADE,
    class_id       INT        NOT NULL REFERENCES group_class(class_id) ON DELETE CASCADE,
    registered_at  TIMESTAMP  NOT NULL DEFAULT CURRENT_TIMESTAMP,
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

-- ---------- triggers ----------
-- rules that can't be done with a plain CHECK since they need to look
-- at other tables/rows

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

-- same rule from the other side: don't let a room shrink below a class already in it
CREATE OR REPLACE FUNCTION check_room_capacity_shrink() RETURNS TRIGGER AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM group_class
               WHERE room_id = NEW.room_id AND capacity > NEW.capacity) THEN
        RAISE EXCEPTION 'Room % has classes larger than new capacity %',
            NEW.room_id, NEW.capacity;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_room_capacity_shrink
BEFORE UPDATE OF capacity ON room
FOR EACH ROW EXECUTE FUNCTION check_room_capacity_shrink();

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
          AND s.session_id <> NEW.session_id
          AND s.start_time < NEW.end_time AND NEW.start_time < s.end_time) THEN
        RAISE EXCEPTION 'Member % already has a PT session in that time range', NEW.member_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_member_pt_overlap
BEFORE INSERT OR UPDATE ON pt_session
FOR EACH ROW EXECUTE FUNCTION check_member_pt_overlap();

-- stop registrations once a class is full
CREATE OR REPLACE FUNCTION check_class_full() RETURNS TRIGGER AS $$
DECLARE
    v_cap   INT;
    v_count INT;
BEGIN
    SELECT capacity INTO v_cap FROM group_class
    WHERE class_id = NEW.class_id
    FOR UPDATE;                      -- lock the class so two people can't grab the last spot at the same time

    SELECT COUNT(*) INTO v_count FROM class_registration
    WHERE class_id = NEW.class_id;

    IF v_count >= v_cap THEN
        RAISE EXCEPTION 'Class % is full (capacity %)', NEW.class_id, v_cap;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_class_full
BEFORE INSERT ON class_registration
FOR EACH ROW EXECUTE FUNCTION check_class_full();
