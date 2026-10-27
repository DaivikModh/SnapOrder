# SnapOrder — Multi-Restaurant Tiffin Service Platform

Full-stack, low-cost multi-restaurant Tiffin ordering platform built with **Node.js + PostgreSQL** and a unified multi-role **Flutter** client (Customer, Restaurant Owner, Platform Administrator).

Built strictly following the architecture and business rules in `AGENTS.md` and 7 ordered PostgreSQL migrations.

---

## 🚀 Quick Start Guide

### 1. Database Setup & Migrations

Make sure PostgreSQL is running on your machine (configured in `backend/.env`).

```bash
cd backend
npm install

# Automatically creates database 'tiffin_db' and applies all 7 ordered migrations:
npm run migrate

# Seeds initial test accounts, approved restaurant, categories, and today's menu:
npm run seed
```

### 2. Run Backend Tests & API Server

```bash
# Run the automated backend integration test suite:
npm test

# Start the Node.js API server (live on http://localhost:3000):
npm run dev
# or
npm start
```

### 3. Run Mobile / Web Frontend (Flutter)

```bash
cd ../mobile_frontend

# Install dependencies:
flutter pub get

# Run smoke test:
flutter test

# Launch the app (Android, Web, Windows, or iOS):
flutter run
```

---

## 👥 Seeded Test Accounts

The seed script creates ready-to-test accounts for all three roles:

| Role | Phone | Password | Details |
| :--- | :--- | :--- | :--- |
| **Platform Admin** | `9876543210` | `adminpassword` | Approves restaurants, verifies UPI IDs, views platform stats |
| **Restaurant Owner** | `9876543211` | `ownerpassword` | Annapurna Tiffin Service (approved, verified UPI `annapurna@upi`) |
| **Customer** | `9876543212` | `customerpassword` | Linked to Annapurna Tiffin Service, saved default address |

> **Tip:** The sign-in screen includes quick **1-tap test chips** to automatically fill any role's credentials for testing!

---

## 🏗 Architecture & Key Features

### 1. Unified Multi-Role Flutter Client
- Single shared codebase with role-scoped screens and backend authorization guards.
- Dynamic switching between:
  - **Customer Screen**: Today's published Thali customization, add-ons selector, live cart subtotal calculations, Cash on Delivery & UPI checkout, order history with **Tap-to-Call restaurant** cancellation action.
  - **Owner Screen**: Draft/copy/publish daily menus, pending/completed/cancelled order queues, **Delivered & Payment Received** single COD action, manual UPI verification, cancellation with audit trail, and daily reports.
  - **Admin Screen**: Restaurant onboarding review queue, Approve / Reject / Suspend actions, UPI verification, and platform-wide statistics.

### 2. Multi-Language Support (Localization)
- Full support for **English (`en`)**, **Hindi (`हिन्दी`)**, and **Gujarati (`ગુજરાતી`)**.
- Fixed interface strings localized via `AppLocalizations`.
- Dynamic food item translations stored in PostgreSQL `content_translations` table.
- Persistent user preference stored in `SharedPreferences` and updated in user profile.

### 3. Strict Backend Authorization & Snapshots
- Authoritative pricing recalculated server-side; client totals are never blindly trusted.
- Database transactions for order placement, item component snapshots, and payments.
- Order and daily menu historical snapshots: subsequent menu or price changes never alter past order records.
- Delivery status and payment status are kept separate:
  - **Cash on Delivery (COD)**: default option, combined "Delivered & Payment Received" action.
  - **Online UPI**: owner registers UPI ID; customer receives UPI URI/intent; payment remains pending until owner manually verifies receipt.
- Strict cancellation rule: Customers cannot cancel directly in-app; customer UI provides tap-to-call restaurant, and only the owner can cancel.
