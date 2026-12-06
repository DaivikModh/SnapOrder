const nodemailer = require("nodemailer");

let customTransportOverride = null;

function isPlaceholder(val) {
  if (!val) return true;
  const lower = String(val).trim().toLowerCase();
  return (
    !lower ||
    lower.includes("your_email") ||
    lower.includes("your_app_password") ||
    lower.includes("your_email_app_password")
  );
}

function getMailConfig() {
  const host = process.env.MAIL_HOST || "smtp.gmail.com";
  const port = parseInt(process.env.MAIL_PORT || "587", 10);
  const secure = process.env.MAIL_SECURE === "true" || port === 465;
  const user = process.env.MAIL_USER || process.env.EMAIL_USER || "";
  const pass = process.env.MAIL_PASSWORD || process.env.EMAIL_PASS || "";
  const fromName = process.env.MAIL_FROM_NAME || "Dream Thali";
  const fromAddress = process.env.MAIL_FROM_ADDRESS || user;

  return { host, port, secure, user, pass, fromName, fromAddress };
}

function isConfigured() {
  if (customTransportOverride) return true;
  const cfg = getMailConfig();
  return !isPlaceholder(cfg.user) && !isPlaceholder(cfg.pass) && !isPlaceholder(cfg.fromAddress);
}

function createTransport() {
  if (customTransportOverride) return customTransportOverride;
  const cfg = getMailConfig();
  if (!isConfigured()) {
    throw new Error("Email service is not configured on the server.");
  }
  return nodemailer.createTransport({
    host: cfg.host,
    port: cfg.port,
    secure: cfg.secure,
    family: 4,
    connectionTimeout: 10000,
    greetingTimeout: 10000,
    socketTimeout: 15000,
    auth: {
      user: cfg.user,
      pass: cfg.pass,
    },
  });
}

function getRecoveryPageUrl() {
  const base = (process.env.APP_PUBLIC_URL || "https://api-snaporder.onrender.com").replace(/\/+$/, "");
  return `${base}/recovery`;
}

async function sendMail({ to, subject, text, html }) {
  const cfg = getMailConfig();
  const transport = createTransport();
  const from = `"${cfg.fromName}" <${cfg.fromAddress || "noreply@dreamthali.com"}>`;
  return transport.sendMail({ from, to, subject, text, html });
}

async function sendPasswordResetOtp({ to, userName, otp, expiryMinutes = 10 }) {
  const safeName = userName || "User";
  const recoveryUrl = getRecoveryPageUrl();

  const subject = "Dream Thali — Password Reset Verification Code";
  const text = [
    `Hello ${safeName},`,
    "",
    "We received a request to reset your Dream Thali account password.",
    "",
    `Your 6-digit recovery code is: ${otp}`,
    `(Select and copy the code above. It expires in ${expiryMinutes} minutes.)`,
    "",
    `Open Dream Thali recovery info: ${recoveryUrl}`,
    "",
    "If you did not request a password reset, please ignore this email. Your password will remain unchanged.",
    "",
    "— Dream Thali Team",
  ].join("\n");

  const html = `
    <div style="font-family: Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; border: 1px solid #eee; border-radius: 12px; color: #222;">
      <h2 style="color: #FF6B2C; margin-top: 0;">Dream Thali Password Reset</h2>
      <p>Hello ${safeName},</p>
      <p>Use the verification code below to reset your Dream Thali password. This code expires in <strong>${expiryMinutes} minutes</strong>.</p>
      <div style="background: #FFF4EE; border: 1px dashed #FF6B2C; border-radius: 10px; padding: 18px; text-align: center; margin: 20px 0;">
        <div style="font-size: 12px; color: #666; margin-bottom: 6px;">Tap and hold or select code to copy</div>
        <div style="font-family: 'Courier New', monospace; font-size: 32px; font-weight: bold; letter-spacing: 6px; color: #111; user-select: all; -webkit-user-select: all;">${otp}</div>
      </div>
      <div style="text-align: center; margin: 20px 0;">
        <a href="${recoveryUrl}" style="display: inline-block; background-color: #FF6B2C; color: #ffffff; text-decoration: none; font-weight: bold; padding: 12px 22px; border-radius: 8px;">Copy OTP &amp; Open Recovery</a>
      </div>
      <p style="font-size: 13px; color: #666;">If you did not request a password reset, please ignore this email. Your password will not be changed.</p>
      <hr style="border: none; border-top: 1px solid #eee; margin: 20px 0;" />
      <p style="font-size: 12px; color: #999; margin-bottom: 0;">Dream Thali • Multi-Restaurant Tiffin Platform</p>
    </div>
  `;

  return sendMail({ to, subject, text, html });
}

async function sendEmailVerificationOtp({ to, userName, otp, expiryMinutes = 10 }) {
  const safeName = userName || "User";
  const subject = "Dream Thali — Verify Your Email Address";
  const text = [
    `Hello ${safeName},`,
    "",
    `Your Dream Thali email verification code is: ${otp}`,
    `This code expires in ${expiryMinutes} minutes.`,
    "",
    "If you did not request this verification, please ignore this email.",
  ].join("\n");

  const html = `
    <div style="font-family: Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; border: 1px solid #eee; border-radius: 12px; color: #222;">
      <h2 style="color: #FF6B2C; margin-top: 0;">Verify Your Dream Thali Email</h2>
      <p>Hello ${safeName},</p>
      <p>Enter the 6-digit code below in the Dream Thali app to verify your email address. It expires in <strong>${expiryMinutes} minutes</strong>.</p>
      <div style="background: #FFF4EE; border: 1px dashed #FF6B2C; border-radius: 10px; padding: 18px; text-align: center; margin: 20px 0;">
        <div style="font-family: 'Courier New', monospace; font-size: 32px; font-weight: bold; letter-spacing: 6px; color: #111; user-select: all; -webkit-user-select: all;">${otp}</div>
      </div>
      <p style="font-size: 13px; color: #666;">If you did not request this, you can safely ignore this email.</p>
    </div>
  `;

  return sendMail({ to, subject, text, html });
}

function getDiagnosticSummary() {
  const cfg = getMailConfig();
  return {
    configured: isConfigured(),
    host: cfg.host,
    port: cfg.port,
    secure: cfg.secure,
    fromName: cfg.fromName,
    fromAddress: isPlaceholder(cfg.fromAddress) ? null : cfg.fromAddress,
  };
}

function setTestTransport(transport) {
  customTransportOverride = transport;
}

module.exports = {
  isConfigured,
  getDiagnosticSummary,
  sendMail,
  sendPasswordResetOtp,
  sendEmailVerificationOtp,
  setTestTransport,
};
