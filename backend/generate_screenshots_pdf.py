import os
import fitz  # PyMuPDF
from PIL import Image

SHOT_DIR = r"C:\Users\abhij\.gemini\antigravity\brain\b4403b54-759b-4491-ab54-a770c87acb04\browser_sandbox\screenshots"
OUTPUT_PDF = r"d:\Hybrid Bar, Restraunt , Hotel rooms , Billing\deviyee_hotel_restaurant\Deviyee_Hotel_Restaurant_All_Pages_Screenshots.pdf"

PAGES = [
    (
        "step_6_shot_1.png",
        "Staff PIN & Role Login Screen",
        "4 visible staff sections (Waiter 3333, Kitchen 5555, Billing Counter 4444, Admin / Owner 1111); stealth Super Admin remains hidden.",
    ),
    (
        "step_20_shot_1.png",
        "Waiter Section - Take Order (Table 4)",
        "Waiter role sees Take Order & KOT Status only, selects numbered tables (Table 1..10, AC Table 1..4, Takeaway) and sends Kitchen KOT.",
    ),
    (
        "step_26_shot_1.png",
        "Kitchen Section - Live Kitchen KOT Queue",
        "Kitchen role receives table-numbered tickets (Table 4 - KOT-K-9C75) and advances Pending -> Preparing -> Ready -> Served.",
    ),
    (
        "step_28_shot_1.png",
        "Billing Counter - Open Tables & Settled Receipts",
        "Billing Counter manages running table bills and settled orders with UPI, Cash, Card, Split filters, and Admin Edit/Delete controls.",
    ),
    (
        "step_32_shot_1.png",
        "Thermal Customer Receipt Modal (Printable & PDF)",
        "Deviyee Hotel Restaurant & Kitchen 80mm thermal receipt with itemized GST (CGST 2.5% + SGST 2.5%), Print Receipt, and Save PDF.",
    ),
    (
        "step_34_shot_1.png",
        "Admin / Owner - Restaurant POS & Menu Management",
        "Full menu grid with Veg/Non-Veg filter, Table Number selector, + Add Dish, and inline Edit badges on every dish card.",
    ),
    (
        "step_39_shot_1.png",
        "Admin CRUD Modal - Edit Dish, Price & Picture",
        "Admin can upload local dish photos or paste image URLs, rename dishes, update Rs. prices, switch categories, and manage capacity.",
    ),
    (
        "step_41_shot_1.png",
        "Admin CRUD Modal - Manage Tables & Categories",
        "Admin can add, rename/edit, and delete Dining Tables, Takeaway Counters, and Menu Categories.",
    ),
    (
        "step_43_shot_1.png",
        "Admin Stock Register - Analytics & AI Reorder",
        "Executive stock KPIs, Kitchen Portion Stock by Category bar chart, and AI Kitchen Reorder Suggestions.",
    ),
    (
        "step_45_shot_1.png",
        "Admin Stock Register - Master Kitchen Menu List",
        "Item-level stock progress bars, price pills, Veg/Non-Veg tags, Edit Dish/Price, and instant Restock controls.",
    ),
    (
        "step_45_shot_2.png",
        "Admin Reports & Analysis - Executive KPIs & Revenue Trend",
        "Range filters (Today, 7 Days, Month, All Time), Gross/Net/GST/AOV KPIs, Revenue Trend chart, and Export Report PDF.",
    ),
    (
        "step_47_shot_1.png",
        "Admin Reports & Analysis - Category, Payment & Tax Breakdown",
        "Category Sales Share donut chart, UPI/Cash/Card/Split payment analysis, and GST Tax Register with Veg/Non-Veg sales mix.",
    ),
    (
        "step_47_shot_2.png",
        "Admin Reports & Analysis - Top Dishes, Staff & Table Matrix",
        "Ranked Top Selling Dishes, Staff Billing Performance, and 16-table Revenue & Occupancy Matrix.",
    ),
    (
        "step_47_shot_3.png",
        "Admin Day-End Settlement Ledger & Expense CRUD",
        "Daily Collections, Digital Settlement, Kitchen Expense Vouchers (Add, Edit, Delete for Admin), and Net Closing Cash Balance.",
    ),
    (
        "step_49_shot_1.png",
        "Sync & Admin - Firebase Cloud Sync & Staff PIN CRUD",
        "Real-time Firestore sync, Admin Menu/Tables shortcuts, visible Staff Accounts & PIN CRUD (Add, Edit, Delete), and Recent Bills.",
    ),
]


def build_pdf():
    doc = fitz.open()
    page_w, page_h = 842.0, 595.0  # A4 Landscape

    c_bg = (0.06, 0.07, 0.08)
    c_card = (0.09, 0.10, 0.13)
    c_teal = (0.18, 0.83, 0.75)
    c_gold = (0.83, 0.69, 0.22)
    c_muted = (0.68, 0.70, 0.75)

    total = len(PAGES)
    for idx, (filename, title, subtitle) in enumerate(PAGES, start=1):
        img_path = os.path.join(SHOT_DIR, filename)
        if not os.path.exists(img_path):
            raise FileNotFoundError(f"Missing screenshot: {img_path}")

        with Image.open(img_path) as im:
            img_w, img_h = im.size

        page = doc.new_page(width=page_w, height=page_h)
        page.draw_rect(fitz.Rect(0, 0, page_w, page_h), fill=c_bg, color=None)

        header_rect = fitz.Rect(24, 16, page_w - 24, 62)
        page.draw_rect(header_rect, fill=c_card, color=c_teal, width=1.0)
        page.insert_text(
            fitz.Point(36, 35),
            f"{idx}. {title}",
            fontsize=13,
            fontname="helv",
            color=c_gold,
        )
        page.insert_text(
            fitz.Point(36, 51),
            subtitle,
            fontsize=8.3,
            fontname="helv",
            color=c_muted,
        )
        page.insert_text(
            fitz.Point(page_w - 110, 41),
            f"Page {idx} of {total}",
            fontsize=10,
            fontname="helv",
            color=c_teal,
        )

        # Fit screenshot cleanly below header with preserved aspect ratio
        avail_x0, avail_y0 = 24.0, 72.0
        avail_x1, avail_y1 = page_w - 24.0, page_h - 24.0
        avail_w = avail_x1 - avail_x0
        avail_h = avail_y1 - avail_y0

        scale = min(avail_w / img_w, avail_h / img_h)
        draw_w = img_w * scale
        draw_h = img_h * scale
        x0 = avail_x0 + (avail_w - draw_w) / 2
        y0 = avail_y0 + (avail_h - draw_h) / 2
        img_rect = fitz.Rect(x0, y0, x0 + draw_w, y0 + draw_h)

        page.insert_image(img_rect, filename=img_path)
        page.draw_rect(img_rect, color=(0.22, 0.25, 0.30), width=0.8)

        page.insert_text(
            fitz.Point(24, page_h - 9),
            "Deviyee Hotel Restaurant POS  |  Waiter, Kitchen, Billing Counter, Admin CRUD & Detailed Reports",
            fontsize=7.5,
            fontname="helv",
            color=c_muted,
        )

    doc.save(OUTPUT_PDF)
    print(f"Generated PDF ({total} pages): {OUTPUT_PDF}")


if __name__ == "__main__":
    build_pdf()
