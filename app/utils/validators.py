# shared validation helpers: email, dates, capacity, overlap detection
import re
from datetime import date, datetime, time


EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def is_valid_email(value: str) -> bool:
    return bool(EMAIL_RE.match(value))


def is_valid_date(value: str) -> bool:
    try:
        date.fromisoformat(value)
        return True
    except ValueError:
        return False


def is_valid_datetime(value: str) -> bool:
    try:
        datetime.fromisoformat(value)
        return True
    except ValueError:
        return False


def is_valid_time(value: str) -> bool:
    try:
        time.fromisoformat(value)
        return True
    except ValueError:
        return False


def prompt_required(label: str) -> str:
    while True:
        value = input(f"  {label}: ").strip()
        if value:
            return value
        print("  This field is required.")


def prompt_optional(label: str, default: str = "") -> str:
    suffix = f" [{default}]" if default else ""
    value = input(f"  {label}{suffix}: ").strip()
    return value or default


def prompt_int(label: str, min_value: int | None = None,
               max_value: int | None = None) -> int:
    while True:
        raw = input(f"  {label}: ").strip()
        try:
            value = int(raw)
        except ValueError:
            print("  Enter a whole number.")
            continue
        if min_value is not None and value < min_value:
            print(f"  Must be >= {min_value}.")
            continue
        if max_value is not None and value > max_value:
            print(f"  Must be <= {max_value}.")
            continue
        return value


def prompt_date(label: str, required: bool = False) -> date | None:
    while True:
        hint = "" if required else " [blank to skip]"
        raw = input(f"  {label} (YYYY-MM-DD){hint}: ").strip()
        if not raw:
            if required:
                print("  This field is required.")
                continue
            return None
        try:
            return date.fromisoformat(raw)
        except ValueError:
            print("  Not a valid date (YYYY-MM-DD).")


def prompt_datetime(label: str, required: bool = False) -> datetime | None:
    while True:
        hint = "" if required else " [blank to skip]"
        raw = input(f"  {label} (YYYY-MM-DD HH:MM){hint}: ").strip()
        if not raw:
            if required:
                print("  This field is required.")
                continue
            return None
        try:
            return datetime.fromisoformat(raw)
        except ValueError:
            print("  Not a valid datetime (YYYY-MM-DD HH:MM).")


def is_yes(value: str) -> bool:
    return value.strip().lower() in ("y", "yes")