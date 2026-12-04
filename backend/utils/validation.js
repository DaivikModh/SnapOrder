const crypto = require("crypto");

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

function normalizeEmail(email) {
  if (typeof email !== "string") return "";
  return email.trim().toLowerCase();
}

function isValidEmail(email) {
  const normalized = normalizeEmail(email);
  if (!normalized || normalized.length > 254) return false;
  return EMAIL_REGEX.test(normalized);
}

/**
 * Generates a cryptographically unpredictable 6-digit numeric OTP.
 */
function generateSecureOtp() {
  return String(crypto.randomInt(100000, 1000000));
}

function getOtpHmacSecret() {
  return process.env.OTP_HMAC_SECRET || process.env.JWT_SECRET || "fallback_secret";
}

function hashOtp(otp) {
  return crypto
    .createHmac("sha256", getOtpHmacSecret())
    .update(String(otp).trim())
    .digest("hex");
}

function verifyOtpHash(otp, storedHash) {
  if (!otp || !storedHash) return false;
  const candidate = hashOtp(otp);
  const a = Buffer.from(candidate, "hex");
  const b = Buffer.from(String(storedHash), "hex");
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

module.exports = {
  normalizeEmail,
  isValidEmail,
  generateSecureOtp,
  hashOtp,
  verifyOtpHash,
};
