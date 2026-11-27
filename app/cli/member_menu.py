# CLI menu for member role
from app.services import member_service


MENU = """
--- Member ---
  1. Register as a new member
  2. Update profile / set goal / add health metric
  3. View health history
  4. View dashboard
  5. Book or reschedule a PT session
  6. Register for a group class
  0. Back
"""


def run() -> None:
    while True:
        print(MENU)
        choice = input("Choose: ").strip()
        if choice == "0":
            return
        if choice == "1":
            member_service.register_member()
        elif choice == "2":
            print("  Not implemented yet.")
        elif choice == "3":
            print("  Not implemented yet.")
        elif choice == "4":
            member_service.view_dashboard()
        elif choice == "5":
            print("  Not implemented yet.")
        elif choice == "6":
            print("  Not implemented yet.")
        else:
            print("  Invalid choice.")