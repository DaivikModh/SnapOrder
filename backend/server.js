const express = require("express");
const cors = require("cors");
const path = require("path");
const fs = require("fs");
require("dotenv").config({ path: path.join(__dirname, ".env") });

const app = express();
const PORT = process.env.PORT || 3000;

// Ensure uploads folder exists
const uploadsDir = path.join(__dirname, "uploads");
if (!fs.existsSync(uploadsDir)) {
  fs.mkdirSync(uploadsDir, { recursive: true });
}

// Middlewares
app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use("/uploads", express.static(uploadsDir));
app.use("/api/uploads", express.static(uploadsDir));

// Route handlers
const authRoutes = require("./routes/auth");
const adminRoutes = require("./routes/admin");
const ownerRoutes = require("./routes/owner");
const customerRoutes = require("./routes/customer");
const notificationRoutes = require("./routes/notifications");
const translationService = require("./services/translationService");
const db = require("./config/db");

// Ensure translations are backfilled
translationService.backfillTranslations(db);

app.use("/api/auth", authRoutes);
app.use("/api/admin", adminRoutes);
app.use("/api/owner", ownerRoutes);
app.use("/api/customer", customerRoutes);
app.use("/api/notifications", notificationRoutes);

// Health check
app.get("/api/health", (req, res) => {
  res.json({
    status: "healthy",
    timestamp: new Date().toISOString(),
    service: "Dream Thali API",
  });
});

// Public recovery helper page (no OTP in URL)
app.get("/recovery", (req, res) => {
  res.setHeader("Content-Type", "text/html; charset=utf-8");
  res.send(`<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Dream Thali — Password Recovery</title>
  <style>
    body { font-family: Arial, sans-serif; background: #fff9f6; color: #222; margin: 0; padding: 32px 16px; }
    .card { max-width: 460px; margin: 0 auto; background: #fff; border: 1px solid #f0dfd6; border-radius: 14px; padding: 28px; box-shadow: 0 4px 16px rgba(0,0,0,0.05); }
    h1 { color: #FF6B2C; font-size: 22px; margin-top: 0; }
    p { line-height: 1.5; color: #444; }
    .tip { background: #FFF4EE; border-left: 4px solid #FF6B2C; padding: 12px 14px; border-radius: 6px; font-size: 14px; }
  </style>
</head>
<body>
  <div class="card">
    <h1>Dream Thali Password Recovery</h1>
    <p>Copy the 6-digit verification code from your email and enter it in the <strong>Reset Password</strong> screen inside the Dream Thali app.</p>
    <div class="tip">For your security, recovery codes expire in 10 minutes and are never placed in web links.</div>
  </div>
</body>
</html>`);
});

// Centralized error handler
app.use((err, req, res, next) => {
  console.error("Unhandled error:", err);
  res.status(500).json({
    success: false,
    message: "An internal server error occurred",
    error: process.env.NODE_ENV === "development" ? err.message : undefined,
  });
});

app.listen(PORT, () => {
  console.log(`===============================================`);
  console.log(` Dream Thali Backend API is live on port ${PORT}`);
  console.log(` Health check: http://localhost:${PORT}/api/health`);
  console.log(`===============================================`);
});

module.exports = app;
