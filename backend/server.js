const express = require("express");
const cors = require("cors");
const path = require("path");
const fs = require("fs");
require("dotenv").config({ path: path.join(__dirname, ".env") });

const app = express();
const PORT = process.env.PORT || 3000;

// Ensure uploads and release app folders exist
const uploadsDir = path.join(__dirname, "uploads");
if (!fs.existsSync(uploadsDir)) {
  fs.mkdirSync(uploadsDir, { recursive: true });
}
const releaseAppDir = path.join(__dirname, "release app");
if (!fs.existsSync(releaseAppDir)) {
  fs.mkdirSync(releaseAppDir, { recursive: true });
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
const appRoutes = require("./routes/app");
const translationService = require("./services/translationService");
const MailService = require("./services/mailService");
const { normalizeEmail, isValidEmail } = require("./utils/validation");
const db = require("./config/db");

// Ensure translations are backfilled
translationService.backfillTranslations(db);

app.use("/api/auth", authRoutes);
app.use("/api/admin", adminRoutes);
app.use("/api/owner", ownerRoutes);
app.use("/api/customer", customerRoutes);
app.use("/api/notifications", notificationRoutes);
app.use("/api/app", appRoutes);

// Health check
app.get("/api/health", (req, res) => {
  res.json({
    status: "healthy",
    timestamp: new Date().toISOString(),
    service: "Dream Thali API",
  });
});

// Test email delivery via URL query param: GET /api/test-email?email=someone@example.com
const testEmailRateMap = new Map();
async function handleTestEmail(req, res) {
  const ip = req.ip || req.socket?.remoteAddress || "unknown";
  const now = Date.now();
  const windowMs = 15 * 60 * 1000;
  const recent = (testEmailRateMap.get(ip) || []).filter((ts) => now - ts < windowMs);
  if (recent.length >= 10) {
    return res.status(429).json({
      success: false,
      message: "Too many test email requests. Please wait a few minutes.",
    });
  }
  recent.push(now);
  testEmailRateMap.set(ip, recent);

  const rawTo = String(req.query.email || req.query.to || "").trim();
  const to = normalizeEmail(rawTo);
  if (!to || !isValidEmail(to)) {
    return res.status(400).json({
      success: false,
      message: "Please provide a valid email in the URL query parameter, e.g. ?email=you@example.com",
    });
  }

  const mailConfig = MailService.getDiagnosticSummary();
  if (!mailConfig.configured) {
    return res.status(503).json({
      success: false,
      message: "Mail service is not configured on the server (check GMAIL_USER and GOOGLE_* OAuth variables).",
      mailConfig,
    });
  }

  try {
    const info = await MailService.sendMail({
      to,
      subject: "Dream Thali — Gmail API Test Email",
      text: `Hello!\n\nThis is a test email from the Dream Thali backend sent at ${new Date().toISOString()} via Gmail API (OAuth 2.0 over HTTPS).\n\n— Dream Thali`,
      html: `<div style="font-family: Arial, sans-serif; max-width: 520px; padding: 20px; border: 1px solid #eee; border-radius: 10px;">
        <h2 style="color: #FF6B2C; margin-top: 0;">Dream Thali Gmail API Test</h2>
        <p>Your backend Gmail API OAuth 2.0 email configuration is working!</p>
        <p style="font-size: 13px; color: #666;">Sent at: ${new Date().toISOString()}</p>
      </div>`,
    });

    return res.json({
      success: true,
      message: `Test email sent successfully to ${to}`,
      to,
      messageId: info?.messageId || null,
      mailConfig,
    });
  } catch (err) {
    console.error("Test email delivery failed:", err.message);
    return res.status(502).json({
      success: false,
      message: "Failed to send test email",
      error: err.message,
      mailConfig,
    });
  }
}

app.get("/api/test-email", handleTestEmail);
app.get("/api/health/test-email", handleTestEmail);
app.get("/api/health/mail", (req, res) => {
  const mailConfig = MailService.getDiagnosticSummary();
  res.status(mailConfig.configured ? 200 : 503).json({
    success: mailConfig.configured,
    mailConfig,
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
