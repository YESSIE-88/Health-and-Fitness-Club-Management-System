# CLI menu for trainer role
from app.services import trainer_service


MENU = """
--- Trainer ---
  1. Set availability
  2. View schedule
  3. Look up a member
  0. Back
"""


def run() -> None:
    while True:
        print(MENU)
        choice = input("Choose: ").strip()
        if choice == "0":
            return
        if choice == "1":
            trainer_service.set_availability()
        elif choice == "2":
            trainer_service.view_schedule()
        elif choice == "3":
            trainer_service.lookup_member()
        else:
            print("  Invalid choice.")