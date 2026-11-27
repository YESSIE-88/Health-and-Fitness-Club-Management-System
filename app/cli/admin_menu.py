# CLI menu for admin role
from app.services import admin_service


MENU = """
--- Admin ---
  1. Book a room
  2. Manage classes
  0. Back
"""


def run() -> None:
    while True:
        print(MENU)
        choice = input("Choose: ").strip()
        if choice == "0":
            return
        if choice == "1":
            admin_service.book_room()
        elif choice == "2":
            admin_service.manage_classes()
        else:
            print("  Invalid choice.")