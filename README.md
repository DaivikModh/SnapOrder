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

### 4. Thali Templates & Published Menu Management (Change 1)

- **Multiple Reusable Thali Templates**:
  - Restaurant owners can create, configure, and maintain multiple reusable Thali templates with independent selling prices, descriptions, and component item lists (quantities, modifiability, required flags).
  - Templates can be selected as starting configurations when drafting or editing daily menus.
  - Template modifications affect the template only, preserving snapshot isolation for previously created daily menus and past order snapshots.
  - Full multi-tenant isolation prevents cross-restaurant template access or modification.
- **Edit Published Daily Menu**:
  - Direct **Edit** action on the Publish Menu page allows owners to update prices, template associations, and component configurations of currently active menus.
  - Changes are server-validated and immediately reflected in customer-facing menus without mutating historical order item prices or snapshot records.
- **Unpublish and Republish Daily Menu**:
  - **Unpublish** action with confirmation dialog transitions published menus back to draft state (`published_at = NULL`).
  - Hides menu from customer app (`GET /api/customer/menu/today` returns null) and firmly rejects new order placement attempts on the backend with HTTP 400.
  - Existing historical orders and past daily menus remain intact and accessible.
  - Owners can edit and republish the menu at any time through the standard publishing workflow.

### 5. Daily Menu, Orders, Add-ons & History (Change 2)

#### Feature 1 — Rename "Today's Published Menu" → "Today's Menu"

- The owner-facing heading now reads **"Today's Menu"** (localized: `today_menu_owner` key).
- Customer-facing `today_menu` key is unchanged.
- All three locales (English, Hindi, Gujarati) updated.

#### Feature 2 — Orders Awaiting Delivery in Today's Menu

- Owner's Daily Menu screen shows all **pending orders placed today** in a dedicated "Awaiting Delivery" section.
- Displays: Order #, customer name, total (₹), payment method & status.
- Reuses existing `pendingOrders` getter from `OwnerProvider` — no new API endpoint required.
- Refresh pulls updated orders from `GET /api/owner/orders`.

#### Feature 3 — Owner Management of Extra Add-ons

- New **"Extra Add-ons"** ListTile added to the Kitchen tab → navigates to `AddonsManagementScreen`.
- Owners can:
  - **Add** a new add-on (name, price, description)
  - **Edit** an existing add-on
  - **Delete** (soft-delete: `is_active = FALSE`) — historical order snapshots remain intact
  - **Toggle Visible/Invisible** (`is_visible` flag) — instantly shows/hides add-on from customers
- New backend routes: `DELETE /api/owner/catalogue/:id`, `PATCH /api/owner/catalogue/:id/visibility`
- Customer `GET /api/customer/menu/today` add-ons query already filters `is_visible = TRUE`.
- Order placement (`POST /api/customer/orders`) now also rejects invisible (`is_visible = FALSE`) add-ons with HTTP 400.

#### Feature 4 — Multiple Thalis Per Restaurant Per Date

- Database: Migration `009_allow_multiple_daily_menus.sql` removed `UNIQUE(restaurant_id, menu_date)` constraint on `daily_menus`.
- Backend: `GET /api/customer/menu/today` returns all published menus for today as `menus: []` array plus a backward-compatible flat `menu.items` array combining all Thali items.
- Order placement validates each `daily_menu_item_id` against its own published menu (not a single global menu ID).
- Owner screen shows each Thali independently with individual Publish/Unpublish/Edit controls.
- "Add Another Thali" button lets owners add a second (or third, etc.) Thali for the same date.

#### Feature 5 — Menu History Button & Dedicated Date-Wise History Screen

- Large **"Recent Menus History"** list section removed from the owner Daily Menu screen.
- Replaced with a compact **"Menu History"** `OutlinedButton` at the bottom.
- Opens `MenuHistoryScreen`:
  - Loads all past daily menus from `GET /api/owner/menus/history?page=1&limit=30`
  - Menus grouped by date (most recent first)
  - Each entry shows: Thali name, price, item count, published/draft status badge
  - Pull-to-refresh + pagination controls
  - Scoped to the authenticated owner's restaurant

#### New API Endpoints (Change 2)

| Method | Path                                  | Description                                    |
| ------ | ------------------------------------- | ---------------------------------------------- |
| DELETE | `/api/owner/catalogue/:id`            | Soft-delete a food item/add-on                 |
| PATCH  | `/api/owner/catalogue/:id/visibility` | Toggle add-on visibility                       |
| GET    | `/api/owner/menus/history`            | Paginated menu history (all Thalis, all dates) |

#### New Flutter Files (Change 2)

- `lib/screens/owner/addons_management_screen.dart` — full CRUD for add-ons
- `lib/screens/owner/menu_history_screen.dart` — date-wise menu history
- `lib/core/services/api_service.dart` — added `patch()` and `delete()` methods
- `test/change2_test.dart` — localization tests for all Change 2 keys

### 6. Owner Navigation, Location Permission & Admin Seed (Change 3)

#### Feature 1 — Remove Pending Orders from Owner Menu Tab

- Pending and awaiting-delivery orders have been removed from the owner's **Menu** tab (`DailyMenuScreen`).
- Orders remain fully accessible and manageable in the **Orders** / **Kitchen** area (`OwnerOrdersScreen`).
- Menu tab is now focused exclusively on daily menu creation, drafting, editing, and publishing.

#### Feature 2 — Location Permission Recovery & Restaurant Fallback

- **Profile Location Recovery**:
  - The customer Profile tab now provides a functional **Enable Location** action.
  - Reflects real-time state: `Location Enabled` or `Location Not Enabled`.
  - When permission is denied, tapping requests permission.
  - When permanently denied, explains how to enable it and offers **Open Settings**.
- **No-Location First-Visit Discovery Fallback**:
  - If a customer first visits discovery without location permission (denied, cancelled, or unavailable), the restaurant list is **not** left empty.
  - Shows all eligible approved restaurants with manual selection.
  - Selecting a restaurant links it to the customer profile and loads its today's menu.
- **Backend**:
  - `GET /api/customer/approved-restaurants` accepts optional `latitude` and `longitude` query params, but gracefully returns all eligible approved restaurants when coordinates are omitted.

#### Feature 3 — Extra Add-ons & Thali Templates on Owner Menu Tab

- The owner's **Menu** tab now features prominent navigation buttons:
  - **Extra Add-ons** (`AddonsManagementScreen`): full add-on CRUD and visibility toggles.
  - **Thali Templates** (`ThaliTemplatesScreen`): reusable Thali template builder and editor.
- Both options remain present in the **Kitchen** tab (`owner_home_screen.dart`), operating on the same underlying screens and data without duplication.

#### Feature 4 — Platform Administrator Seed Migration

- Platform administrator user is created as an authoritative database entry via Migration `013_admin_user.sql`.
- Admin password is encrypted with `bcrypt` (salt rounds = 10); plaintext is never stored in PostgreSQL.
- Database entry is idempotent with `ON CONFLICT (phone) DO UPDATE`.

### 7. Dropdown Overflow Fix, Reports Date Drill-down & Timezone Persistence (Change 4)

#### Feature 1 — Mobile Dropdown Overflow Fix (Select Starting Template)

- Fixed horizontal pixel overflow in `daily_menu_screen.dart` when opening "Create Draft Menu" and "Edit Menu" dialogs on narrow mobile screens.
- **Constraints**: Wrapped dialog content in `ConstrainedBox` with responsive width boundaries (`maxWidth: 400`, `minWidth: MediaQuery.of(ctx).size.width * 0.75`).
- **Flexible Layout**: Wrapped the dropdown label in `Flexible(child: Text(..., overflow: TextOverflow.ellipsis))`.
- **Dropdown Expansion**: Configured `DropdownButtonFormField` with `isExpanded: true` to prevent container width blowout.
- **Item Truncation**: Truncated long template names cleanly with `TextOverflow.ellipsis` and `maxLines: 1`.

#### Feature 2 — Owner Reports Tab: Orders for Selected Date

- Enabled date drill-down in `reports_screen.dart`:
  - Interactive date selector with prominent display of selected date and a **Change Date** date-picker action.
  - Automatically fetches and displays all orders belonging to that date across **all statuses** (`pending`, `delivered`, `cancelled`).
  - Itemized breakdown for every order: Order ID, customer name & phone, order timestamp, item lines with quantities and unit prices, payment method and status badge, and total price.
  - Interactive date summary metrics card (Gross Order Value, Collected Sales, Delivered Orders, Cancelled Orders).
  - Clean empty state (`No orders found for this date.`), loading indicators, and error retry handling.
  - Localization: Full English, Hindi, and Gujarati support for all new interface strings.
- **Backend Endpoints**:
  - `GET /api/owner/orders?date=YYYY-MM-DD` and `GET /api/owner/reports/orders?date=YYYY-MM-DD`.
  - Joins `orders`, `users`, `payments`, and `order_items`.
  - Date filtering evaluates `(o.created_at AT TIME ZONE 'Asia/Kolkata')::DATE = $date::DATE` without filtering out pending or cancelled orders.
  - Enforces strict multi-tenant isolation by `restaurant_id = req.user.restaurantId`.

#### Feature 3 — Timezone Discrepancy & "Disappearing Data" Bug Fix

- **Root Cause Analysis**: Node.js controllers were computing "today" via `new Date().toISOString().split("T")[0]`. Because India operates at `Asia/Kolkata` (UTC+05:30), between 12:00 AM midnight and 05:30 AM IST, UTC is still the _previous calendar day_. This caused menus and orders created after midnight to query against yesterday's UTC date, leading customers to see "Today's menu has not been published yet" and owners to see zero orders on page refresh.
- **Resolution**:
  - Replaced UTC ISO splitting with `Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Kolkata" }).format(new Date())`.
  - Updated PostgreSQL queries in customer and owner controllers to evaluate `(CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Kolkata')::DATE` and `(o.created_at AT TIME ZONE 'Asia/Kolkata')::DATE`.
  - Orders placed near midnight (e.g. 11:59 PM vs 12:01 AM IST) are now reliably assigned to the correct business day.

### 8. Standard Form Inputs, Dynamic Menu Translation, Account Avatars & Backend Dish Photos (Change 5)

#### Feature 1 — Clean, Standard, Non-Animated Inputs (Flutter)

- Converted all input fields across the Flutter client (`ThemeData.inputDecorationTheme`) to use `floatingLabelBehavior: FloatingLabelBehavior.always`.
- Eliminates distracting floating label animations and border collisions when fields are filled.
- Static, clean outlined inputs with dedicated visual states for default, focused, disabled, and error.

#### Feature 2 — Dynamic Menu Item Translation (Hindi & Gujarati)

- Built-in culinary translation pipeline and domain dictionary (`backend/services/translationService.js`).
- Automatically translates and caches newly created or updated food items, thali templates, and daily menus into Hindi (`hi`) and Gujarati (`gu`) in the `content_translations` table.
- Backend customer menu endpoint (`GET /api/customer/menu/today`) joins `content_translations` for daily menu items, components, and add-ons using the client's `Accept-Language` header or `?lang=` query param, with graceful fallback to English.
- Flutter `ApiService` automatically attaches `Accept-Language: <lang>` to all requests.
- Customer Thali cards, component chips, and cart views dynamically render localized titles and descriptions.

#### Feature 3 — Optional Profile Avatar on Account Registration

- Migration `010_user_avatar_and_dish_photo.sql`: Added nullable `avatar_url` column to `users`.
- Backend endpoint: `POST /api/auth/avatar` handles multipart image upload with `multer` into `backend/uploads/avatars/`.
  - Validates image MIME types (`image/jpeg`, `image/png`, `image/webp`) and enforces 5 MB size limit.
  - Returns static path `/uploads/avatars/<filename>`.
- Registration endpoints (`POST /api/auth/register`, `POST /api/auth/register-owner`) support optional `avatar_url` (defaults to `null` if skipped).
- Flutter client adds a `ProfileAvatarPicker` widget to customer and owner registration screens, with optional indicator, preset selection, and photo clearing.
- Profile screens display the saved avatar with fallback to standard initials or person icon.

#### Feature 4 — Backend-Only Dish Photo Support (Zero Frontend Changes)

- Migration `010_user_avatar_and_dish_photo.sql`: Added nullable `photo_url` column to `food_items`.
- Storage directory: `backend/uploads/dishes/` exposed via static serving at `/uploads/dishes/...`.
- Backend endpoints:
  - `POST /api/owner/catalogue/:id/photo`: Uploads/updates dish photo with strict owner authentication and multi-tenant restaurant ownership check.
  - `DELETE /api/owner/catalogue/:id/photo`: Sets `photo_url` to `null` and safely unlinks orphaned image files.
- `photo_url` included in owner catalogue and customer menu JSON payloads for future frontend consumption.
- **Zero frontend UI changes**: No photo pickers or placeholders added to Flutter dish screens in this phase.

---

### 9. Change 6 — Profile-Only Logout, Android Role-Based Notifications, and Customer Active Order Banner

#### Feature 1 — Profile-Only Logout Architecture

- **Problem Solved**: Logout actions previously rendered in shared persistent AppBars across non-profile tabs, cluttering screens and increasing accidental sign-outs.
- **Implementation**:
  - **Customer**: Removed Logout icon button from the main top `AppBar`. The Logout button is now exclusively located on the Customer **Profile** tab as a styled red ListTile with confirmation.
  - **Restaurant Owner**: Removed any top bar logout actions from non-profile screens. The Logout button is exclusively located in the Owner **Kitchen & Account (Profile)** tab.
  - **Platform Administrator**: Refactored `AdminHomeScreen` into a clean two-tab view (`Directory` and `Profile`). The Directory tab features zero logout buttons in its AppBar, and the dedicated Profile tab cleanly displays admin identity, role badge, language selector, and the red Logout button.

#### Feature 2 — Android Notification Alerts for Order, Menu & Approval Events

- **Android Manifest & Permissions**:
  - Added `<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>` and `<uses-permission android:name="android.permission.VIBRATE"/>` to `android/app/src/main/AndroidManifest.xml`.
  - Added high-importance Android notification channel:
    - **Channel ID**: `snaporder_alerts`
    - **Channel Name**: `SnapOrder Alerts`
    - **Description**: `Notifications for order updates, menu alerts, and platform approvals`
    - **Importance**: `Importance.max`, Priority: `Priority.high`, vibration and sound enabled.
  - Clean runtime permission handling for Android 13+ (`API 33+`) without blocking normal app usage if denied.
- **Backend Notification Architecture**:
  - Migration `011_notifications_and_device_tokens.sql`: Adds `user_device_tokens` table for Android device token registration and indexing on `notifications(user_id, is_read, created_at DESC)`.
  - Service `backend/services/notificationService.js`: Implements centralized role-isolated notification triggers with dynamic multilingual text (English, Hindi, Gujarati) based on user's `preferred_language`:
    1. **Order Placed**: Customer gets confirmation alert; Restaurant Owner gets incoming order alert (`new_order`).
    2. **Order Cancelled**: Customer is notified with cancellation reason; Restaurant Owner receives confirmation alert.
    3. **Order Revived**: Restaurant Owner receives alert when an order is restored to active status.
    4. **Restaurant Approved**: Restaurant Owner receives alert when onboarding is approved by platform admin.
    5. **Approval Request Received**: Platform Administrator receives alert when a new restaurant registers and enters review queue.
    6. **New Menu Posted**: Customers linked to that restaurant receive alert when today's daily menu is published.
  - **Order Revival Endpoint**:
    - `POST /api/owner/orders/:id/revive`: Safely transitions an order from `cancelled` back to `pending`, clears cancellation fields, records audit event `order_revived`, dispatches notification, and enforces multi-tenant restaurant isolation.
  - **Endpoints**:
    - `GET /api/notifications`: Retrieves user notifications with pagination and unread counts (strictly user/tenant-isolated).
    - `PATCH /api/notifications/:id/read`: Marks individual notification as read.
    - `POST /api/notifications/read-all`: Marks all user notifications as read.
    - `POST /api/notifications/device-token`: Registers device token for push dispatch.
- **Flutter Notification Service**:
  - `NotificationService.instance` in `mobile_frontend/lib/core/services/notification_service.dart` handles local notification channels, runtime permissions, background sync/polling, and in-memory alert history for testing.

#### Feature 3 — Customer Homepage Bottom Active Order Banner

- **Component**: Built `ActiveOrderBanner` (`mobile_frontend/lib/widgets/active_order_banner.dart`).
- **Placement**: Anchored at the bottom of `CustomerHomeScreen`, positioned **immediately above the bottom navigation bar** (`NavigationBar`).
- **Scroll Accessibility**: Added dynamic bottom padding (`90px`) to `_buildMenuTab` so scrollable items and add-ons are never obscured by the floating banner.
- **Displayed Data**:
  - Order number / ID (e.g., `Order #1042`).
  - Order status badge (e.g., `Awaiting Delivery`, localized in `en`, `hi`, `gu`).
  - Payment status & method summary (e.g., `COD`, `UPI (Pending)`, `UPI (Paid)`).
  - Item count and total amount (`₹`).
  - Multi-order indicator (e.g., `+1 more`) when multiple active orders exist.
- **Tap Interaction**: Tapping the banner switches active tab to the Customer's **Orders** tab (`_currentIndex = 1`).
- **Lifecycle & Persistence**:
  - Visible whenever the customer has active/in-progress orders (`order_status == 'pending'`).
  - Hides automatically once orders are marked `delivered` or `cancelled`.
  - Reopening the app or refreshing data restores the banner automatically from PostgreSQL authoritative order state.

### 10. Change 7 — Extra Add-on Sorting, Customer Manual Order Calling, & Owner Manual Order Flow

#### Feature 1 — Add-on Visibility Sorting in Owner Catalogue

- **Filter Chips**: Added `All Add-ons (<count>)`, `Visible (<count>)`, and `Invisible (<count>)` choice chips at the top of `AddonsManagementScreen`.
- **Dynamic Filtering**: Filters items in memory without screen reload or unintended database updates on filter toggle.
- **Full Functionality Preserved**: Visibility toggle switch (`PATCH /api/owner/catalogue/:id/visibility`), dish photo uploads/deletions, editing, and deletion remain functional across all filter modes.
- **Empty State**: Displays localized `no_addons_match_filter` message when no items match the selected visibility filter.

#### Feature 2 — Customer Calling for Manual Order

- **Direct Calling Card**: Prominently displayed under Today's Menu section when the customer has **no active orders** (`!cust.hasActiveOrder`) and the selected approved restaurant has a valid `contact_phone`.
- **System Dialer Integration**: Tapping the call button invokes device phone dialer via `url_launcher` (`tel:<contact_phone>`).
- **Safe Fallback**: Displays localized snackbar `unable_to_open_dialer` if the device cannot launch the dialer.
- **Conditional Visibility**: Card is automatically hidden whenever `cust.hasActiveOrder == true`, preventing accidental duplicate manual orders while an active order is in progress.

#### Feature 3 — Owner Manual Order Placement Flow

- **Entry Point**: A prominent `FloatingActionButton` with label "Manual Order" in `OwnerOrdersScreen` navigates to `ManualOrderScreen`.
- **Customer Dropdown with Dynamic Search**:
  - Fetches customer list via `GET /api/owner/customers` sorted alphabetically A–Z.
  - Built-in dynamic search filters customers by name or phone without requiring a separate Search button.
  - **Pinned New Customer Option**: Permanently pinned at the very top of the list, separated by a visual divider, and never filtered out by search text.
  - Displays localized `no_customers_found` if search yields no registered customer matches.
- **Existing vs. Guest Customers**:
  - **Existing Customer**: Binds the order to the customer's actual `user.id`. The order immediately appears in the customer's order history (`GET /api/customer/orders`) and triggers an order confirmation notification.
  - **New Customer (Guest)**: Safely represented in database with `orders.customer_id = NULL` (via migration `012_manual_orders.sql`), preserving foreign key integrity without invalid user reference collisions. API response contract returns `user_id = 1` / `customer_id = 1` and `customer_name = 'New Customer'` (or custom guest name) for client compatibility.
  - Optional guest contact phone and name inputs stored in `orders.guest_contact_phone` and `orders.guest_customer_name`.
- **Authoritative Backend Pricing & Inventory**:
  - Server recalculates line item prices against today's published daily menu (`daily_menu_items`) and catalogue add-ons (`food_items`).
  - Strict multi-tenant restaurant isolation enforced (`400 Bad Request` if attempting to order items from another restaurant).
  - Records creator in `created_by_user_id` and logs audit event `order_created_manual`.
- **Orders & Kitchen Display**:
  - `OwnerOrdersScreen` displays a distinct `MANUAL ORDER` badge on manual order cards.
  - Included in daily financial reports (`GET /api/owner/reports`).

---

## 🗄️ Persistence Audit & Data Integrity Report

### 1. Database & Persistence Architecture

- **Primary Source of Truth**: PostgreSQL 14+ (`tiffin_db`) via Node.js `pg.Pool` connection pooling (`backend/config/db.js`).
- **No Transient or In-Memory State**: Runtime application state is never solely held in memory, mock stores, or transient global variables. All reads and writes hit PostgreSQL directly through parameterized queries and multi-statement ACID transactions (`BEGIN ... COMMIT / ROLLBACK`).
- **Client Cache Rehydration**: Client state managed by Flutter `Provider` (`OwnerProvider`, `CustomerProvider`) pulls authoritative data on screen initialization and pull-to-refresh directly from backend REST APIs.

### 2. Entity Storage Mapping

| Entity                     | Storage Medium | Source of Truth Table                    | Notes                                                                                                                                                                                                                                                                        |
| :------------------------- | :------------- | :--------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Users & Roles**          | PostgreSQL     | `users`                                  | Passwords hashed with `bcrypt` (10 rounds). Roles: `customer`, `owner`, `admin`. Optional `avatar_url`.                                                                                                                                                                      |
| **Restaurants**            | PostgreSQL     | `restaurants`                            | Holds owner profile, approval status, UPI IDs, address, and coordinates.                                                                                                                                                                                                     |
| **Catalogue & Add-ons**    | PostgreSQL     | `food_items`, `categories`               | Soft-deletable (`is_active`), toggleable customer visibility (`is_visible`), optional dish `photo_url`.                                                                                                                                                                      |
| **Thali Templates**        | PostgreSQL     | `thali_templates`, `template_components` | Independent reusable configurations; changes do not mutate past orders.                                                                                                                                                                                                      |
| **Daily Menus**            | PostgreSQL     | `daily_menus`, `daily_menu_items`        | Date-stamped (`menu_date`), multiple thalis per date supported, published/draft status.                                                                                                                                                                                      |
| **Orders & Items**         | PostgreSQL     | `orders`, `order_items`                  | Historical price/name snapshots preserved permanently in database. Supports online & manual guest orders (migration `012_manual_orders.sql`: nullable `customer_id`, `is_manual_order`, `order_source`, `created_by_user_id`, `guest_customer_name`, `guest_contact_phone`). |
| **Payments**               | PostgreSQL     | `payments`                               | Tracks COD cash collection and UPI transaction references & verification timestamps.                                                                                                                                                                                         |
| **Notifications**          | PostgreSQL     | `notifications`                          | Role-specific alerts for orders, menus, and approvals with read tracking.                                                                                                                                                                                                    |
| **Device Tokens**          | PostgreSQL     | `user_device_tokens`                     | Native Android notification registration per user.                                                                                                                                                                                                                           |
| **Content Translations**   | PostgreSQL     | `content_translations`                   | Dynamic multi-lingual item translations (English, Hindi, Gujarati).                                                                                                                                                                                                          |
| **Client Session & Token** | Device Storage | `SharedPreferences`                      | JWT token (`token`), user role, and user language preference (`language_code`).                                                                                                                                                                                              |

### 3. Environment Variables & Connectivity

The backend requires the following environment variables configured in `backend/.env`:

```env
PORT=3000
DB_HOST=127.0.0.1
DB_PORT=5432
DB_NAME=tiffin_db
DB_USER=postgres
DB_PASSWORD=postgres
JWT_SECRET=your_jwt_secret_key
NODE_ENV=development
```

### 4. Running Migrations & Verifying Persistence

1. Run ordered migrations to create tables, foreign keys, and indexes:
   ```bash
   cd backend
   npm run migrate
   ```
2. Seed baseline accounts and verify database records:
   ```bash
   npm run seed
   ```
3. Verify persistence roundtrip via automated test suite:
   ```bash
   npm test
   ```
   Directly executes queries against `tiffin_db` validating that orders, menus, and users survive process restarts and remain authoritatively stored.
