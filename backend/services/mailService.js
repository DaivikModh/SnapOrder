const { google } = require("googleapis");

let customTransportOverride = null;

function isPlaceholder(val) {
  if (!val) return true;
  const lower = String(val).trim().toLowerCase();
  return (
    !lower ||
    lower.includes("your_google_") ||
    lower.includes("your_email") ||
    lower.includes("your_app_password") ||
    lower.includes("re_your_api_key_here")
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
  return {
    gmailUser: String(process.env.GMAIL_USER || "").trim(),
    clientId: String(process.env.GOOGLE_CLIENT_ID || "").trim(),
    clientSecret: String(process.env.GOOGLE_CLIENT_SECRET || "").trim(),
    redirectUri: String(process.env.GOOGLE_REDIRECT_URI || "").trim(),
    refreshToken: String(process.env.GOOGLE_REFRESH_TOKEN || "").trim(),
  };
}

function isConfigured() {
  if (customTransportOverride) return true;
  const cfg = getMailConfig();
  return (
    !isPlaceholder(cfg.gmailUser) &&
    !isPlaceholder(cfg.clientId) &&
    !isPlaceholder(cfg.clientSecret) &&
    !isPlaceholder(cfg.refreshToken)
  );
}

function getDiagnosticSummary() {
  const cfg = getMailConfig();
  return {
    provider: "gmail_api",
    configured: isConfigured(),
    gmailUser: isPlaceholder(cfg.gmailUser) ? null : cfg.gmailUser,
    clientIdConfigured: !isPlaceholder(cfg.clientId),
    clientSecretConfigured: !isPlaceholder(cfg.clientSecret),
    redirectUriConfigured: !isPlaceholder(cfg.redirectUri),
    refreshTokenConfigured: !isPlaceholder(cfg.refreshToken),
  };
}

function getRecoveryPageUrl() {
  const base = (process.env.APP_PUBLIC_URL || "https://api-snaporder.onrender.com").replace(/\/+$/, "");
  return `${base}/recovery`;
}

function encodeBase64Url(str) {
  return Buffer.from(str, "utf8")
    .toString("base64")
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

function buildRawMimeMessage({ from, to, subject, text, html }) {
  const boundary = `----=_DreamThali_${Date.now()}_${Math.random().toString(36).slice(2)}`;
  const encodedSubject = `=?UTF-8?B?${Buffer.from(String(subject || ""), "utf8").toString("base64")}?=`;

  const lines = [
    `From: ${from}`,
    `To: ${to}`,
    `Subject: ${encodedSubject}`,
    "MIME-Version: 1.0",
    `Content-Type: multipart/alternative; boundary="${boundary}"`,
    "",
    `--${boundary}`,
    'Content-Type: text/plain; charset="UTF-8"',
    "Content-Transfer-Encoding: 7bit",
    "",
    text || "",
    "",
    `--${boundary}`,
    'Content-Type: text/html; charset="UTF-8"',
    "Content-Transfer-Encoding: 7bit",
    "",
    html || text || "",
    "",
    `--${boundary}--`,
  ];

  return encodeBase64Url(lines.join("\r\n"));
}

async function sendMail({ to, subject, text, html }) {
  const recipient = String(to || "").trim();
  if (!recipient || !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(recipient)) {
    throw new Error("Invalid recipient email address.");
  }

  const cfg = getMailConfig();
  const fromEmail = !isPlaceholder(cfg.gmailUser) ? cfg.gmailUser : "dreamthali.info@gmail.com";
  const fromHeader = `"Dream Thali" <${fromEmail}>`;

  if (customTransportOverride) {
    return customTransportOverride.sendMail({
      from: fromHeader,
      to: recipient,
      subject,
      text,
      html,
    });
  }

  if (isPlaceholder(cfg.gmailUser)) {
    throw new Error("GMAIL_USER is missing or not configured on the server.");
  }
  if (isPlaceholder(cfg.clientId)) {
    throw new Error("GOOGLE_CLIENT_ID is missing or not configured on the server.");
  }
  if (isPlaceholder(cfg.clientSecret)) {
    throw new Error("GOOGLE_CLIENT_SECRET is missing or not configured on the server.");
  }
  if (isPlaceholder(cfg.refreshToken)) {
    throw new Error("GOOGLE_REFRESH_TOKEN is missing or not configured on the server.");
  }

  const oauth2Client = new google.auth.OAuth2(
    cfg.clientId,
    cfg.clientSecret,
    !isPlaceholder(cfg.redirectUri) ? cfg.redirectUri : undefined
  );
  oauth2Client.setCredentials({
    refresh_token: cfg.refreshToken,
  });

  const gmail = google.gmail({ version: "v1", auth: oauth2Client });
  const raw = buildRawMimeMessage({
    from: fromHeader,
    to: recipient,
    subject,
    text,
    html,
  });

  try {
    const response = await gmail.users.messages.send({
      userId: "me",
      requestBody: { raw },
    });

    const messageId = response?.data?.id;
    if (!messageId) {
      throw new Error("Gmail API did not return a message ID.");
    }

    return { messageId, data: response.data };
  } catch (err) {
    const status = err?.code || err?.response?.status || null;
    const apiError = err?.response?.data?.error;
    const errorCode =
      typeof apiError === "string"
        ? apiError
        : apiError?.status || err?.errors?.[0]?.reason || "GMAIL_API_ERROR";

    console.error("Gmail API delivery error:", {
      status,
      errorCode,
      message: err?.message || "Unknown Gmail API error",
    });

    const wrapped = new Error(
      errorCode === "invalid_grant"
        ? "Google OAuth refresh token is invalid or expired. Please re-authorize Gmail API."
        : err?.message || "Failed to send email via Gmail API."
    );
    wrapped.code = errorCode;
    throw wrapped;
  }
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
  buildRawMimeMessage,
  sendMail,
  sendPasswordResetOtp,
  sendEmailVerificationOtp,
  setTestTransport,
};
