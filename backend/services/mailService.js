const { Resend } = require("resend");

let customTransportOverride = null;

function isPlaceholder(val) {
  if (!val) return true;
  const lower = String(val).trim().toLowerCase();
  return (
    !lower ||
    lower.includes("re_your_api_key_here") ||
    lower.includes("your-verified-domain") ||
    lower.includes("your_email") ||
    lower.includes("your_app_password")
  );
}

function escapeHtml(str) {
  return String(str || "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function getMailConfig() {
  const apiKey = String(process.env.RESEND_API_KEY || "").trim();
  const from = String(process.env.MAIL_FROM || "").trim();
  return { apiKey, from };
}

function isConfigured() {
  if (customTransportOverride) return true;
  const cfg = getMailConfig();
  return !isPlaceholder(cfg.apiKey) && !isPlaceholder(cfg.from);
}

function getDiagnosticSummary() {
  const cfg = getMailConfig();
  return {
    provider: "resend",
    configured: isConfigured(),
    apiKeyConfigured: !isPlaceholder(cfg.apiKey),
    fromConfigured: !isPlaceholder(cfg.from),
    from: isPlaceholder(cfg.from) ? null : cfg.from,
  };
}

function getRecoveryPageUrl() {
  const base = (process.env.APP_PUBLIC_URL || "https://api-snaporder.onrender.com").replace(/\/+$/, "");
  return `${base}/recovery`;
}

async function sendMail({ to, subject, text, html }) {
  const recipient = String(to || "").trim();
  if (!recipient || !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(recipient)) {
    throw new Error("Invalid recipient email address.");
  }

  const cfg = getMailConfig();
  const fromAddress = cfg.from || "Dream Thali <noreply@dreamthali.com>";

  if (customTransportOverride) {
    return customTransportOverride.sendMail({
      from: fromAddress,
      to: recipient,
      subject,
      text,
      html,
    });
  }

  if (isPlaceholder(cfg.apiKey)) {
    throw new Error("Resend API key is not configured on the server.");
  }
  if (isPlaceholder(cfg.from)) {
    throw new Error("Sender email address (MAIL_FROM) is not configured on the server.");
  }

  const resend = new Resend(cfg.apiKey);
  const { data, error } = await resend.emails.send({
    from: cfg.from,
    to: recipient,
    subject,
    text,
    html,
  });

  if (error || !data || !data.id) {
    const errMsg = error?.message || "Resend email delivery failed.";
    console.error("Resend API delivery error:", {
      name: error?.name || "ResendError",
      statusCode: error?.statusCode || null,
      message: errMsg,
    });
    const err = new Error(errMsg);
    err.code = error?.name || "RESEND_ERROR";
    throw err;
  }

  return { messageId: data.id, data };
}

async function sendPasswordResetOtp({ to, userName, otp, expiryMinutes = 10 }) {
  const safeName = userName || "User";
  const htmlName = escapeHtml(safeName);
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
    <div style="font-family: Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; border: 1px solid #eee; border-radius: 12px; color: #222; background: #ffffff;">
      <h2 style="color: #FF6B2C; margin-top: 0;">Dream Thali Password Reset</h2>
      <p>Hello ${htmlName},</p>
      <p>Use the 6-digit verification code below to reset your Dream Thali password. This code expires in <strong>${expiryMinutes} minutes</strong>.</p>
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
  const htmlName = escapeHtml(safeName);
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
    <div style="font-family: Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; border: 1px solid #eee; border-radius: 12px; color: #222; background: #ffffff;">
      <h2 style="color: #FF6B2C; margin-top: 0;">Verify Your Dream Thali Email</h2>
      <p>Hello ${htmlName},</p>
      <p>Enter the 6-digit code below in the Dream Thali app to verify your email address. It expires in <strong>${expiryMinutes} minutes</strong>.</p>
      <div style="background: #FFF4EE; border: 1px dashed #FF6B2C; border-radius: 10px; padding: 18px; text-align: center; margin: 20px 0;">
        <div style="font-size: 12px; color: #666; margin-bottom: 6px;">Tap and hold or select code to copy</div>
        <div style="font-family: 'Courier New', monospace; font-size: 32px; font-weight: bold; letter-spacing: 6px; color: #111; user-select: all; -webkit-user-select: all;">${otp}</div>
      </div>
      <p style="font-size: 13px; color: #666;">If you did not request this, you can safely ignore this email.</p>
      <hr style="border: none; border-top: 1px solid #eee; margin: 20px 0;" />
      <p style="font-size: 12px; color: #999; margin-bottom: 0;">Dream Thali • Multi-Restaurant Tiffin Platform</p>
    </div>
  `;

  return sendMail({ to, subject, text, html });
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
