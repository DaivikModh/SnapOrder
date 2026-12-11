# Dream Thali (SnapOrder)

**Dream Thali** is a multi-role tiffin and meal ordering platform built with a **Flutter** mobile application and a **Node.js / Express + PostgreSQL** backend. It connects customers with local tiffin kitchens and restaurants, supporting daily menu publishing, custom thali ordering, role-based dashboards (Customer, Owner/Staff, Admin), localization, and email verification/password recovery.

---

## 📱 Download the Android App (APK)

While Google Play Store approval is in progress, you can download the latest Android APK directly:

- **Direct APK Download:** [`https://api-snaporder.onrender.com/api/app/download`](https://api-snaporder.onrender.com/api/app/download)
- **Release Status / Metadata:** [`https://api-snaporder.onrender.com/api/app/version`](https://api-snaporder.onrender.com/api/app/version)

> On Android, tap the download link, allow installation from your browser if prompted, and install `app-release.apk`.

---

## 🛠 Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **Mobile App** | Flutter, Dart, Provider, `http`, `shared_preferences`, `flutter_local_notifications`, `geolocator`, `image_picker`, `flutter_localizations` (`intl`) |
| **Backend API** | Node.js, Express 5, PostgreSQL (`pg`), JWT (`jsonwebtoken`), `bcrypt`, `multer`, `cors`, `dotenv` |
| **Email Delivery** | Google Gmail API (`googleapis` OAuth 2.0 over HTTPS) |
| **Deployment** | Render (Backend API) + GitHub Releases (APK hosting via `APP_RELEASE_URL`) |

---

## 📁 Repository Structure

```text
SnapOrder/
├── backend/                # Node.js + Express REST API & PostgreSQL integration
│   ├── config/             # Database connection pool
│   ├── controllers/        # Route business logic (auth, customer, owner, admin, notifications, app)
│   ├── middlewares/        # JWT authentication, role guards, image upload handling
│   ├── models/             # Data access helpers
│   ├── release app/        # Local APK staging folder (APK files are gitignored)
│   ├── routes/             # Express route definitions
│   ├── scripts/            # Database migrations, seeders, and cleanup scripts
│   ├── services/           # Mail (Gmail API), notifications, and translation services
│   ├── tests/              # Backend API & unit test suites
│   ├── uploads/            # Uploaded images (avatars, dishes, restaurants — gitignored)
│   ├── .env.example        # Backend environment variable template
│   └── server.js           # Express application entry point
├── mobile_frontend/        # Flutter mobile application (Android / iOS / Web / Desktop)
│   ├── assets/             # App images and branding assets
│   ├── lib/                # Dart source code
│   ├── .env.example        # Frontend environment variable template
│   └── pubspec.yaml        # Flutter dependencies and configuration
├── privacy_policy/         # App privacy policy pages
└── GMAIL_API_SETUP.md      # Guide for configuring Gmail API OAuth 2.0 email delivery
```

---

## 🚀 Getting Started

### Prerequisites

- **Node.js** (v18+ recommended) & **npm**
- **PostgreSQL**
- **Flutter SDK** (Dart `^3.11.1`)

### 1. Backend Setup

```bash
cd backend
npm install
```

Create a `.env` file from the template and fill in your local PostgreSQL, JWT, and Gmail API credentials:

```bash
cp .env.example .env
```

Run database migrations and (optionally) seed sample data, then start the server:

```bash
npm run migrate
npm run seed
npm start
```

The API will be available at `http://localhost:3000` (health check: `GET /api/health`).

To run backend tests:

```bash
node tests/appRelease.test.js
node tests/change13.test.js
```

### 2. Mobile Frontend Setup

```bash
cd mobile_frontend
flutter pub get
```

Create a `.env` file from `mobile_frontend/.env.example`:

```bash
cp .env.example .env
```

Update `API_BASE_URL` in `.env` for your target environment (e.g., `http://10.0.2.2:3000/api` for Android Emulator or `http://127.0.0.1:3000/api` for Desktop/Web), then run:

```bash
flutter run
```

---

## 🌐 Core API Endpoints

| Prefix / Endpoint | Description |
| :--- | :--- |
| `GET /api/health` | Service health check |
| `GET /api/health/mail` | Gmail API OAuth 2.0 configuration diagnostic |
| `/api/auth` | Registration, login, profile avatar, and OTP password recovery |
| `/api/customer` | Browse kitchens, daily menus, cart, and order placement |
| `/api/owner` | Kitchen management, dishes, daily thali publishing, and order fulfillment |
| `/api/admin` | Platform administration and approvals |
| `/api/notifications` | User notification retrieval and management |
| `GET /api/app/download` | Public Android APK download (streams local APK or redirects to `APP_RELEASE_URL`) |
| `GET /api/app/version` | Public APK availability and metadata |

---

## 🔒 Public Repository Security Notes

- Environment files (`*.env`) and binary uploads (`backend/uploads/*`, `backend/release app/*`) are excluded via `.gitignore`.
- Never commit `.env` files, database credentials, JWT secrets, or Google OAuth refresh tokens.
- For production hosting on Render, configure environment variables in the Render Dashboard and set `APP_RELEASE_URL` to your GitHub Release `.apk` asset URL.
