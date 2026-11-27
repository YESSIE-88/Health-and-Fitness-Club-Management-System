# member operations: register, profile, health history, dashboard, PT booking, class registration
import psycopg2
import psycopg2.errors

from app import db
from app.utils import validators


def register_member() -> None:
    """Operation 1: create a new member with a unique email."""
    print("\n--- New member registration ---")
    first_name = validators.prompt_required("First name")
    last_name = validators.prompt_required("Last name")
    email = validators.prompt_required("Email")
    if not validators.is_valid_email(email):
        print("  That doesn't look like a valid email.")
        return
    phone = validators.prompt_optional("Phone")
    dob = validators.prompt_date("Date of birth")
    gender = validators.prompt_optional("Gender (M/F/O)").upper() or None
    if gender and gender not in ("M", "F", "O"):
        print("  Gender must be M, F, or O.")
        return

    try:
        row = db.execute(
            """
            INSERT INTO member
                (first_name, last_name, email, phone, date_of_birth, gender)
            VALUES (%s, %s, %s, %s, %s, %s)
            RETURNING member_id, first_name, last_name, email
            """,
            (first_name, last_name, email, phone or None, dob, gender),
        )
    except psycopg2.errors.UniqueViolation:
        print(f"  Email '{email}' is already registered.")
        return
    except psycopg2.errors.CheckViolation as exc:
        print(f"  Validation failed: {exc.diag.message_primary}")
        return

    print(f"  Registered {row['first_name']} {row['last_name']} "
          f"(member_id={row['member_id']}, email={row['email']})")


def view_dashboard() -> None:
    """Operation 4: show a member's dashboard from member_dashboard_view."""
    print("\n--- Member dashboard ---")
    member_id = validators.prompt_int("Member ID")
    row = db.fetch_one(
        "SELECT * FROM member_dashboard_view WHERE member_id = %s",
        (member_id,),
    )
    if row is None:
        print(f"  No member with id {member_id}.")
        return

    def show(key: str, label: str, suffix: str = "") -> None:
        value = row[key]
        print(f"  {label:<24}{'-' if value is None else f'{value}{suffix}'}")

    print(f"  Member: {row['full_name']} <{row['email']}>")
    show("latest_weight", "Latest weight (kg)")
    show("latest_height", "Latest height (cm)")
    show("latest_heart_rate", "Latest heart rate")
    show("latest_body_fat_pct", "Latest body fat (%)")
    show("latest_metric_at", "Last metric recorded")
    show("active_goals", "Active goals")
    show("past_class_count", "Past classes attended")
    show("upcoming_pt_sessions", "Upcoming PT sessions")
    show("upcoming_group_classes", "Upcoming group classes")


#TODO: Needs DML implemented

def update_profile() -> None:
    print("  Not implemented yet.")


def add_health_metric() -> None:
    print("  Not implemented yet.")


def set_goal() -> None:
    print("  Not implemented yet.")


def view_health_history() -> None:
    print("  Not implemented yet.")


def book_pt_session() -> None:
    print("  Not implemented yet.")


def register_for_group_class() -> None:
    print("  Not implemented yet.")