# entrypoint: role selection -> role-specific menu
import sys

import psycopg2

from app import db
from app.cli import admin_menu, member_menu, trainer_menu


ROLES = {
    "1": ("Member", member_menu.run),
    "2": ("Trainer", trainer_menu.run),
    "3": ("Admin", admin_menu.run),
    "0": ("Quit", None),
}


def check_connection() -> None:
    try:
        with db.cursor() as cur:
            cur.execute("SELECT 1")
    except psycopg2.OperationalError as exc:
        print("Could not connect to the database.")
        print(f"  {exc}")
        print("Check .env and that PostgreSQL is running.")
        sys.exit(1)


def main() -> None:
    check_connection()
    while True:
        print()
        print("=== Health & Fitness Club Management System ===")
        for key, (name, _) in ROLES.items():
            print(f"  {key}. {name}")
        choice = input("Select a role: ").strip()
        entry = ROLES.get(choice)
        if entry is None:
            print("Invalid choice.")
            continue
        _, handler = entry
        if handler is None:
            print("Goodbye.")
            return
        try:
            handler()
        except KeyboardInterrupt:
            print("\nReturned to role menu.")
        except Exception as exc:
            print(f"Error: {exc}")


if __name__ == "__main__":
    main()