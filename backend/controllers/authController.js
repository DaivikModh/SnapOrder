const bcrypt = require("bcrypt");
const jwt = require("jsonwebtoken");
const db = require("../config/db");
const NotificationService = require("../services/notificationService");
const MailService = require("../services/mailService");
const { safeUnlinkDiskPath, safeDeleteUploadIfUnreferenced } = require("../middlewares/upload");
const {
  normalizeEmail,
  isValidEmail,
  generateSecureOtp,
  hashOtp,
  verifyOtpHash,
} = require("../utils/validation");

const JWT_SECRET = process.env.JWT_SECRET || "fallback_secret";
const OTP_EXPIRY_MINUTES = 10;
const OTP_COOLDOWN_SECONDS = 60;
const OTP_MAX_ATTEMPTS = 5;

const GENERIC_RECOVERY_MESSAGE =
  "If an account with these details exists and has a verified email, a recovery code will be sent.";

const generateToken = (userId, role, tokenVersion = 0) => {
  return jwt.sign({ userId, role, tokenVersion }, JWT_SECRET, { expiresIn: "30d" });
};

function cleanupRequestFiles(req) {
  if (req.file) safeUnlinkDiskPath(req.file.path);
  if (req.files) {
    const list = Array.isArray(req.files) ? req.files : Object.values(req.files).flat();
    for (const f of list) {
      safeUnlinkDiskPath(f.path);
    }
  }
}

const AuthController = {
  // Register Customer
  registerCustomer: async (req, res) => {
    const client = await db.getClient();
    const { name, phone, email, password, preferred_language, restaurant_id, address_line, landmark, avatar_url } =
      req.body;
    try {
      if (!name || !phone || !password || !email) {
        if (avatar_url) await safeDeleteUploadIfUnreferenced(db, avatar_url);
        return res.status(400).json({
          success: false,
          message: "Name, phone number, email address, and password are required",
        });
      }

      const normalizedEmail = normalizeEmail(email);
      if (!isValidEmail(normalizedEmail)) {
        if (avatar_url) await safeDeleteUploadIfUnreferenced(db, avatar_url);
        return res.status(400).json({
          success: false,
          message: "Please enter a valid email address",
        });
      }

      // Check existing phone
      const existing = await client.query("SELECT id FROM users WHERE phone = $1", [phone.trim()]);
      if (existing.rowCount > 0) {
        if (avatar_url) await safeDeleteUploadIfUnreferenced(db, avatar_url);
        return res.status(409).json({
          success: false,
          message: "An account with this phone number already exists",
        });
      }

      // Check case-insensitive email uniqueness
      const existingEmail = await client.query(
        "SELECT id FROM users WHERE LOWER(BTRIM(email)) = $1",
        [normalizedEmail]
      );
      if (existingEmail.rowCount > 0) {
        if (avatar_url) await safeDeleteUploadIfUnreferenced(db, avatar_url);
        return res.status(409).json({
          success: false,
          message: "An account with this email address already exists",
        });
      }

      await client.query("BEGIN");

      const passwordHash = await bcrypt.hash(password, 10);
      const lang = ["en", "hi", "gu"].includes(preferred_language) ? preferred_language : "en";

      const userRes = await client.query(
        `INSERT INTO users (name, phone, email, email_verified_at, password_hash, role, preferred_language, avatar_url)
         VALUES ($1, $2, $3, NOW(), $4, 'customer', $5, $6)
         RETURNING id, name, phone, email, email_verified_at, role, preferred_language, avatar_url, token_version`,
        [name.trim(), phone.trim(), normalizedEmail, passwordHash, lang, avatar_url ? avatar_url.trim() : null]
      );
      const user = userRes.rows[0];

      // If restaurant_id provided, verify restaurant is approved
      let targetRestaurantId = null;
      if (restaurant_id) {
        const restRes = await client.query(
          "SELECT id FROM restaurants WHERE id = $1 AND approval_status = 'approved'",
          [restaurant_id]
        );
        if (restRes.rowCount > 0) {
          targetRestaurantId = restRes.rows[0].id;
        }
      }

      await client.query(
        `INSERT INTO customer_profiles (user_id, restaurant_id) VALUES ($1, $2)`,
        [user.id, targetRestaurantId]
      );

      // Add address if provided
      if (address_line) {
        await client.query(
          `INSERT INTO customer_addresses 
            (customer_id, label, recipient_name, phone, address_line, landmark, is_default)
           VALUES ($1, 'Home', $2, $3, $4, $5, TRUE)`,
          [user.id, user.name, user.phone, address_line.trim(), landmark ? landmark.trim() : null]
        );
      }

      await client.query("COMMIT");

      const token = generateToken(user.id, user.role, user.token_version ?? 0);
      delete user.token_version;

      return res.status(201).json({
        success: true,
        message: "Customer registered successfully",
        token,
        user,
        linked_restaurant_id: targetRestaurantId,
      });
    } catch (error) {
      await client.query("ROLLBACK");
      if (avatar_url) await safeDeleteUploadIfUnreferenced(db, avatar_url);
      if (error.code === "23505") {
        return res.status(409).json({
          success: false,
          message: "Phone number or email address is already registered",
        });
      }
      console.error("Register customer error:", error);
      return res.status(500).json({ success: false, message: "Error registering customer account" });
    } finally {
      client.release();
    }
  },

  // Register Restaurant Owner (Pending admin approval)
  registerOwner: async (req, res) => {
    const client = await db.getClient();
    const {
      name,
      phone,
      email,
      password,
      preferred_language,
      restaurant_name,
      restaurant_address,
      restaurant_phone,
      upi_id,
      upi_account_type,
      avatar_url,
      photo_url,
      auto_upi_verification_enabled,
    } = req.body;

    // Files uploaded via multipart/form-data (if any)
    const uploadedAvatarFile = req.files?.avatar?.[0];
    const uploadedRestaurantPhotoFile = req.files?.restaurant_photo?.[0];

    const resolvedAvatarUrl = uploadedAvatarFile
      ? `/uploads/avatars/${uploadedAvatarFile.filename}`
      : avatar_url
      ? avatar_url.trim()
      : null;

    const resolvedRestaurantPhotoUrl = uploadedRestaurantPhotoFile
      ? `/uploads/restaurants/${uploadedRestaurantPhotoFile.filename}`
      : photo_url
      ? photo_url.trim()
      : null;

    try {
      if (!name || !phone || !email || !password || !restaurant_name || !restaurant_phone) {
        cleanupRequestFiles(req);
        return res.status(400).json({
          success: false,
          message: "Owner name, phone, email, password, restaurant name, and restaurant contact phone are required",
        });
      }

      const normalizedEmail = normalizeEmail(email);
      if (!isValidEmail(normalizedEmail)) {
        cleanupRequestFiles(req);
        return res.status(400).json({
          success: false,
          message: "Please enter a valid email address",
        });
      }

      const existing = await client.query("SELECT id FROM users WHERE phone = $1", [phone.trim()]);
      if (existing.rowCount > 0) {
        cleanupRequestFiles(req);
        return res.status(409).json({
          success: false,
          message: "An account with this phone number already exists",
        });
      }

      const existingEmail = await client.query(
        "SELECT id FROM users WHERE LOWER(BTRIM(email)) = $1",
        [normalizedEmail]
      );
      if (existingEmail.rowCount > 0) {
        cleanupRequestFiles(req);
        return res.status(409).json({
          success: false,
          message: "An account with this email address already exists",
        });
      }

      const trimmedUpi = upi_id ? upi_id.trim() : null;
      if (trimmedUpi) {
        const vpaRegex = /^[\w.\-]+@[\w.\-]+$/;
        if (!vpaRegex.test(trimmedUpi)) {
          cleanupRequestFiles(req);
          return res.status(400).json({
            success: false,
            message: "Invalid UPI ID format (e.g., username@bank)",
          });
        }
        if (!["personal", "merchant"].includes(upi_account_type)) {
          cleanupRequestFiles(req);
          return res.status(400).json({
            success: false,
            message: "UPI account type must be either 'personal' or 'merchant'",
          });
        }
      }

      const autoUpiEnabled =
        auto_upi_verification_enabled === true || auto_upi_verification_enabled === "true";

      await client.query("BEGIN");

      const passwordHash = await bcrypt.hash(password, 10);
      const lang = ["en", "hi", "gu"].includes(preferred_language) ? preferred_language : "en";

      const userRes = await client.query(
        `INSERT INTO users (name, phone, email, email_verified_at, password_hash, role, preferred_language, avatar_url)
         VALUES ($1, $2, $3, NOW(), $4, 'owner', $5, $6)
         RETURNING id, name, phone, email, email_verified_at, role, preferred_language, avatar_url, token_version`,
        [name.trim(), phone.trim(), normalizedEmail, passwordHash, lang, resolvedAvatarUrl]
      );
      const user = userRes.rows[0];

      const restRes = await client.query(
        `INSERT INTO restaurants 
          (owner_id, name, address, contact_phone, photo_url, approval_status, upi_id, upi_account_type, upi_verification_status, auto_upi_verification_enabled)
         VALUES ($1, $2, $3, $4, $5, 'pending', $6, $7, 'pending', $8)
         RETURNING *`,
        [
          user.id,
          restaurant_name.trim(),
          restaurant_address ? restaurant_address.trim() : null,
          restaurant_phone.trim(),
          resolvedRestaurantPhotoUrl,
          trimmedUpi,
          trimmedUpi ? upi_account_type : null,
          autoUpiEnabled,
        ]
      );
      const restaurant = restRes.rows[0];

      // Notify platform administrator(s) of new restaurant approval request
      try {
        await NotificationService.notifyApprovalRequestReceived(client, {
          restaurant,
          owner: user,
        });
      } catch (notifErr) {
        console.error("Error notifying admin of restaurant approval request:", notifErr);
      }

      await client.query("COMMIT");

      const token = generateToken(user.id, user.role, user.token_version ?? 0);
      delete user.token_version;

      return res.status(201).json({
        success: true,
        message: "Restaurant owner account created. Restaurant is pending platform administrator approval.",
        token,
        user,
        restaurant,
      });
    } catch (error) {
      await client.query("ROLLBACK");
      cleanupRequestFiles(req);
      if (error.code === "23505") {
        return res.status(409).json({
          success: false,
          message: "Phone number or email address is already registered",
        });
      }
      console.error("Register owner error:", error);
      return res.status(500).json({ success: false, message: "Error registering restaurant owner" });
    } finally {
      client.release();
    }
  },

  // Login (supports legacy users with NULL email; phone remains login identifier)
  login: async (req, res) => {
    try {
      const { phone, password } = req.body;

      if (!phone || !password) {
        return res.status(400).json({
          success: false,
          message: "Phone number and password are required",
        });
      }

      const userRes = await db.query(
        `SELECT id, name, phone, email, email_verified_at, password_hash, role, preferred_language, avatar_url, is_active, token_version
         FROM users WHERE phone = $1`,
        [phone.trim()]
      );

      if (userRes.rowCount === 0) {
        return res.status(401).json({ success: false, message: "Invalid phone number or password" });
      }

      const user = userRes.rows[0];
      if (!user.is_active) {
        return res.status(403).json({ success: false, message: "This account has been deactivated" });
      }

      const isMatch = await bcrypt.compare(password, user.password_hash);
      if (!isMatch) {
        return res.status(401).json({ success: false, message: "Invalid phone number or password" });
      }

      const token = generateToken(user.id, user.role, user.token_version ?? 0);
      delete user.password_hash;
      delete user.token_version;

      let restaurant = null;
      let customerProfile = null;

      if (user.role === "owner") {
        const restRes = await db.query("SELECT * FROM restaurants WHERE owner_id = $1", [user.id]);
        restaurant = restRes.rowCount > 0 ? restRes.rows[0] : null;
      } else if (user.role === "rider" || user.role === "manager") {
        const staffRes = await db.query(
          `SELECT r.*, rs.role as staff_role, rs.is_active as staff_active 
           FROM restaurant_staff rs 
           JOIN restaurants r ON r.id = rs.restaurant_id 
           WHERE rs.user_id = $1 AND rs.is_active = TRUE`,
          [user.id]
        );
        restaurant = staffRes.rowCount > 0 ? staffRes.rows[0] : null;
      } else if (user.role === "customer") {
        const custRes = await db.query(
          `SELECT cp.*, r.name as restaurant_name, r.approval_status as restaurant_status, r.contact_phone as restaurant_phone, r.upi_id as restaurant_upi, r.photo_url as restaurant_photo_url
           FROM customer_profiles cp
           LEFT JOIN restaurants r ON r.id = cp.restaurant_id
           WHERE cp.user_id = $1`,
          [user.id]
        );
        customerProfile = custRes.rowCount > 0 ? custRes.rows[0] : null;
      }

      return res.json({
        success: true,
        message: "Login successful",
        token,
        user,
        restaurant,
        customerProfile,
      });
    } catch (error) {
      console.error("Login error:", error);
      return res.status(500).json({ success: false, message: "Internal server error" });
    }
  },

  // Get current user profile details
  getMe: async (req, res) => {
    try {
      const user = { ...req.user };
      delete user.token_version;
      let restaurant = null;
      let customerProfile = null;
      let addresses = [];

      if (user.role === "owner") {
        const restRes = await db.query("SELECT * FROM restaurants WHERE owner_id = $1", [user.id]);
        restaurant = restRes.rowCount > 0 ? restRes.rows[0] : null;
      } else if (user.role === "rider" || user.role === "manager") {
        const staffRes = await db.query(
          `SELECT r.*, rs.role as staff_role, rs.is_active as staff_active 
           FROM restaurant_staff rs 
           JOIN restaurants r ON r.id = rs.restaurant_id 
           WHERE rs.user_id = $1 AND rs.is_active = TRUE`,
          [user.id]
        );
        restaurant = staffRes.rowCount > 0 ? staffRes.rows[0] : null;
      } else if (user.role === "customer") {
        const custRes = await db.query(
          `SELECT cp.*, r.name as restaurant_name, r.approval_status as restaurant_status, r.contact_phone as restaurant_phone, r.upi_id as restaurant_upi, r.photo_url as restaurant_photo_url
           FROM customer_profiles cp
           LEFT JOIN restaurants r ON r.id = cp.restaurant_id
           WHERE cp.user_id = $1`,
          [user.id]
        );
        customerProfile = custRes.rowCount > 0 ? custRes.rows[0] : null;

        const addrRes = await db.query(
          "SELECT * FROM customer_addresses WHERE customer_id = $1 ORDER BY is_default DESC, id DESC",
          [user.id]
        );
        addresses = addrRes.rows;
      }

      return res.json({
        success: true,
        user,
        restaurant,
        customerProfile,
        addresses,
      });
    } catch (error) {
      console.error("GetMe error:", error);
      return res.status(500).json({ success: false, message: "Internal server error" });
    }
  },

  // Authenticated profile avatar upload (Customer, Owner, Staff, Admin)
  uploadProfileAvatar: async (req, res) => {
    if (!req.file) {
      return res.status(400).json({ success: false, message: "No avatar image provided" });
    }
    const newAvatarUrl = `/uploads/avatars/${req.file.filename}`;
    try {
      const oldAvatarUrl = req.user.avatar_url;

      const result = await db.query(
        `UPDATE users SET avatar_url = $1, updated_at = NOW()
         WHERE id = $2
         RETURNING id, name, phone, email, email_verified_at, role, preferred_language, avatar_url`,
        [newAvatarUrl, req.user.id]
      );

      if (oldAvatarUrl && oldAvatarUrl !== newAvatarUrl) {
        await safeDeleteUploadIfUnreferenced(db, oldAvatarUrl);
      }

      return res.json({
        success: true,
        message: "Profile photo updated successfully",
        avatar_url: newAvatarUrl,
        user: result.rows[0],
      });
    } catch (error) {
      safeUnlinkDiskPath(req.file.path);
      console.error("uploadProfileAvatar error:", error);
      return res.status(500).json({ success: false, message: "Error uploading profile photo" });
    }
  },

  // Authenticated profile avatar delete (restores initials fallback)
  deleteProfileAvatar: async (req, res) => {
    try {
      const oldAvatarUrl = req.user.avatar_url;
      const result = await db.query(
        `UPDATE users SET avatar_url = NULL, updated_at = NOW()
         WHERE id = $1
         RETURNING id, name, phone, email, email_verified_at, role, preferred_language, avatar_url`,
        [req.user.id]
      );

      if (oldAvatarUrl) {
        await safeDeleteUploadIfUnreferenced(db, oldAvatarUrl);
      }

      return res.json({
        success: true,
        message: "Profile photo removed",
        user: result.rows[0],
      });
    } catch (error) {
      console.error("deleteProfileAvatar error:", error);
      return res.status(500).json({ success: false, message: "Error removing profile photo" });
    }
  },

  // Update profile
  updateProfile: async (req, res) => {
    try {
      const { name, preferred_language, avatar_url, email } = req.body;
      const updates = [];
      const values = [];
      let idx = 1;
      const oldAvatarUrl = req.user.avatar_url;

      if (name !== undefined) {
        if (!name || !name.trim()) {
          return res.status(400).json({ success: false, message: "Name cannot be empty" });
        }
        updates.push(`name = $${idx++}`);
        values.push(name.trim());
      }
      if (preferred_language && ["en", "hi", "gu"].includes(preferred_language)) {
        updates.push(`preferred_language = $${idx++}`);
        values.push(preferred_language);
      }
      if (avatar_url !== undefined) {
        updates.push(`avatar_url = $${idx++}`);
        values.push(avatar_url ? avatar_url.trim() : null);
      }
      if (email !== undefined) {
        const normalized = normalizeEmail(email);
        if (!normalized || !isValidEmail(normalized)) {
          return res.status(400).json({ success: false, message: "Please enter a valid email address" });
        }
        const dup = await db.query(
          "SELECT id FROM users WHERE LOWER(BTRIM(email)) = $1 AND id <> $2",
          [normalized, req.user.id]
        );
        if (dup.rowCount > 0) {
          return res.status(409).json({
            success: false,
            message: "This email address is already in use by another account",
          });
        }
        if (normalized !== normalizeEmail(req.user.email || "")) {
          updates.push(`email = $${idx++}`);
          values.push(normalized);
          updates.push(`email_verified_at = NULL`);
        }
      }

      if (updates.length === 0) {
        const safeUser = { ...req.user };
        delete safeUser.token_version;
        return res.json({ success: true, user: safeUser });
      }

      updates.push(`updated_at = NOW()`);
      values.push(req.user.id);

      const q = `UPDATE users SET ${updates.join(", ")} WHERE id = $${idx}
                 RETURNING id, name, phone, email, email_verified_at, role, preferred_language, avatar_url`;
      const result = await db.query(q, values);

      if (avatar_url !== undefined && oldAvatarUrl && oldAvatarUrl !== result.rows[0].avatar_url) {
        await safeDeleteUploadIfUnreferenced(db, oldAvatarUrl);
      }

      return res.json({
        success: true,
        message: "Profile updated successfully",
        user: result.rows[0],
      });
    } catch (error) {
      if (error.code === "23505") {
        return res.status(409).json({
          success: false,
          message: "This email address is already in use by another account",
        });
      }
      console.error("Update profile error:", error);
      return res.status(500).json({ success: false, message: "Error updating profile" });
    }
  },

  // Send OTP to verify a new/changed email address in Edit Profile
  sendEmailVerificationOtp: async (req, res) => {
    try {
      const normalized = normalizeEmail(req.body.email);
      if (!isValidEmail(normalized)) {
        return res.status(400).json({ success: false, message: "Please enter a valid email address" });
      }

      // Check uniqueness against other users
      const dup = await db.query(
        "SELECT id FROM users WHERE LOWER(BTRIM(email)) = $1 AND id <> $2",
        [normalized, req.user.id]
      );
      if (dup.rowCount > 0) {
        return res.status(409).json({
          success: false,
          message: "This email address is already in use by another account",
        });
      }

      // Check cooldown
      const userRow = (
        await db.query(
          "SELECT email_verification_last_sent_at FROM users WHERE id = $1",
          [req.user.id]
        )
      ).rows[0];

      if (userRow?.email_verification_last_sent_at) {
        const elapsed = (Date.now() - new Date(userRow.email_verification_last_sent_at).getTime()) / 1000;
        if (elapsed < OTP_COOLDOWN_SECONDS) {
          const waitSec = Math.ceil(OTP_COOLDOWN_SECONDS - elapsed);
          return res.status(429).json({
            success: false,
            message: `Please wait ${waitSec} seconds before requesting another code.`,
          });
        }
      }

      const otp = generateSecureOtp();
      const otpHash = hashOtp(otp);

      await db.query(
        `UPDATE users
         SET email_verification_pending_email = $1,
             email_verification_otp_hash = $2,
             email_verification_otp_expires_at = NOW() + INTERVAL '${OTP_EXPIRY_MINUTES} minutes',
             email_verification_otp_attempts = 0,
             email_verification_last_sent_at = NOW(),
             updated_at = NOW()
         WHERE id = $3`,
        [normalized, otpHash, req.user.id]
      );

      try {
        await MailService.sendEmailVerificationOtp({
          to: normalized,
          userName: req.user.name,
          otp,
          expiryMinutes: OTP_EXPIRY_MINUTES,
        });
      } catch (mailErr) {
        await db.query(
          `UPDATE users
           SET email_verification_pending_email = NULL,
               email_verification_otp_hash = NULL,
               email_verification_otp_expires_at = NULL,
               email_verification_otp_attempts = 0,
               email_verification_last_sent_at = NULL
           WHERE id = $1`,
          [req.user.id]
        );
        console.error("sendEmailVerificationOtp mail error:", mailErr.code || "", mailErr.message);
        const detail = !MailService.isConfigured()
          ? "Server mail environment variables (MAIL_USER / MAIL_PASSWORD) are not configured."
          : `Unable to send verification email right now (${mailErr.code || "SMTP_ERROR"}). Please check server mail configuration.`;
        return res.status(503).json({
          success: false,
          message: detail,
        });
      }

      return res.json({
        success: true,
        message: "Verification code sent to your email address.",
      });
    } catch (error) {
      console.error("sendEmailVerificationOtp error:", error);
      return res.status(500).json({ success: false, message: "Error sending verification code" });
    }
  },

  // Verify OTP and persist verified email in users table
  verifyEmailOtp: async (req, res) => {
    const client = await db.getClient();
    try {
      const otp = String(req.body.otp || "").trim();
      if (!/^\d{6}$/.test(otp)) {
        return res.status(400).json({ success: false, message: "Please enter the 6-digit verification code" });
      }

      await client.query("BEGIN");
      const userRes = await client.query(
        `SELECT id, email_verification_pending_email, email_verification_otp_hash,
                email_verification_otp_expires_at, email_verification_otp_attempts
         FROM users WHERE id = $1 FOR UPDATE`,
        [req.user.id]
      );
      const user = userRes.rows[0];

      if (
        !user ||
        !user.email_verification_pending_email ||
        !user.email_verification_otp_hash ||
        !user.email_verification_otp_expires_at
      ) {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: "No pending email verification found. Please request a new code.",
        });
      }

      if (new Date(user.email_verification_otp_expires_at).getTime() <= Date.now()) {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: "Verification code has expired. Please request a new code.",
        });
      }

      if ((user.email_verification_otp_attempts || 0) >= OTP_MAX_ATTEMPTS) {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: "Maximum verification attempts exceeded. Please request a new code.",
        });
      }

      if (!verifyOtpHash(otp, user.email_verification_otp_hash)) {
        const nextAttempts = (user.email_verification_otp_attempts || 0) + 1;
        const exhausted = nextAttempts >= OTP_MAX_ATTEMPTS;
        await client.query(
          `UPDATE users
           SET email_verification_otp_attempts = $1,
               email_verification_otp_hash = CASE WHEN $2 THEN NULL ELSE email_verification_otp_hash END,
               email_verification_otp_expires_at = CASE WHEN $2 THEN NULL ELSE email_verification_otp_expires_at END
           WHERE id = $3`,
          [nextAttempts, exhausted, req.user.id]
        );
        await client.query("COMMIT");
        return res.status(400).json({ success: false, message: "Invalid verification code." });
      }

      const verifiedEmail = normalizeEmail(user.email_verification_pending_email);
      const dup = await client.query(
        "SELECT id FROM users WHERE LOWER(BTRIM(email)) = $1 AND id <> $2",
        [verifiedEmail, req.user.id]
      );
      if (dup.rowCount > 0) {
        await client.query("ROLLBACK");
        return res.status(409).json({
          success: false,
          message: "This email address is already in use by another account",
        });
      }

      const updated = await client.query(
        `UPDATE users
         SET email = $1,
             email_verified_at = NOW(),
             email_verification_pending_email = NULL,
             email_verification_otp_hash = NULL,
             email_verification_otp_expires_at = NULL,
             email_verification_otp_attempts = 0,
             email_verification_last_sent_at = NULL,
             updated_at = NOW()
         WHERE id = $2
         RETURNING id, name, phone, email, email_verified_at, role, preferred_language, avatar_url`,
        [verifiedEmail, req.user.id]
      );

      await client.query("COMMIT");
      return res.json({
        success: true,
        message: "Email verified successfully",
        user: updated.rows[0],
      });
    } catch (error) {
      try {
        await client.query("ROLLBACK");
      } catch (_) {}
      console.error("verifyEmailOtp error:", error);
      return res.status(500).json({ success: false, message: "Error verifying email" });
    } finally {
      client.release();
    }
  },

  // Public Forgot Password: request 6-digit OTP to verified email (all roles)
  forgotPassword: async (req, res) => {
    try {
      const rawIdentifier = String(req.body.identifier || req.body.email || req.body.phone || "").trim();
      if (!rawIdentifier) {
        return res.status(400).json({
          success: false,
          message: "Please enter your phone number or verified email address",
        });
      }

      const normalizedEmail = normalizeEmail(rawIdentifier);
      const userRes = await db.query(
        `SELECT id, name, phone, email, email_verified_at, is_active, password_reset_last_sent_at
         FROM users
         WHERE phone = $1 OR (LOWER(BTRIM(email)) = $2 AND email_verified_at IS NOT NULL)
         LIMIT 1`,
        [rawIdentifier, normalizedEmail]
      );

      if (userRes.rowCount === 0) {
        return res.json({ success: true, message: GENERIC_RECOVERY_MESSAGE });
      }

      const user = userRes.rows[0];
      if (!user.is_active || !user.email || !user.email_verified_at) {
        return res.json({ success: true, message: GENERIC_RECOVERY_MESSAGE });
      }

      // Per-account resend cooldown (do not disclose account existence)
      if (user.password_reset_last_sent_at) {
        const elapsedSec = (Date.now() - new Date(user.password_reset_last_sent_at).getTime()) / 1000;
        if (elapsedSec < OTP_COOLDOWN_SECONDS) {
          return res.json({ success: true, message: GENERIC_RECOVERY_MESSAGE });
        }
      }

      const otp = generateSecureOtp();
      const otpHash = hashOtp(otp);

      await db.query(
        `UPDATE users
         SET password_reset_otp_hash = $1,
             password_reset_otp_expires_at = NOW() + INTERVAL '${OTP_EXPIRY_MINUTES} minutes',
             password_reset_otp_attempts = 0,
             password_reset_last_sent_at = NOW(),
             updated_at = NOW()
         WHERE id = $2`,
        [otpHash, user.id]
      );

      try {
        await MailService.sendPasswordResetOtp({
          to: user.email,
          userName: user.name,
          otp,
          expiryMinutes: OTP_EXPIRY_MINUTES,
        });
      } catch (mailErr) {
        // Clear OTP state so failed mail delivery never leaves a dangling/claimed reset
        await db.query(
          `UPDATE users
           SET password_reset_otp_hash = NULL,
               password_reset_otp_expires_at = NULL,
               password_reset_otp_attempts = 0,
               password_reset_last_sent_at = NULL
           WHERE id = $1`,
          [user.id]
        );
        console.error("forgotPassword mail delivery error:", mailErr.message);
        return res.status(503).json({
          success: false,
          message: "Unable to send recovery email at the moment. Please try again later.",
        });
      }

      return res.json({ success: true, message: GENERIC_RECOVERY_MESSAGE });
    } catch (error) {
      console.error("forgotPassword error:", error);
      return res.status(500).json({ success: false, message: "Error processing password recovery request" });
    }
  },

  // Public Reset Password: verify OTP, update password, clear OTP fields to NULL, revoke sessions
  resetPassword: async (req, res) => {
    const client = await db.getClient();
    try {
      const rawIdentifier = String(req.body.identifier || req.body.email || req.body.phone || "").trim();
      const otp = String(req.body.otp || "").trim();
      const newPassword = String(req.body.new_password || "");

      if (!rawIdentifier || !/^\d{6}$/.test(otp) || newPassword.length < 6) {
        return res.status(400).json({
          success: false,
          message: "Phone/email, 6-digit recovery code, and a new password (min 6 characters) are required",
        });
      }

      const normalizedEmail = normalizeEmail(rawIdentifier);

      await client.query("BEGIN");

      const userRes = await client.query(
        `SELECT id, email, email_verified_at, is_active,
                password_reset_otp_hash, password_reset_otp_expires_at, password_reset_otp_attempts
         FROM users
         WHERE phone = $1 OR (LOWER(BTRIM(email)) = $2 AND email_verified_at IS NOT NULL)
         LIMIT 1
         FOR UPDATE`,
        [rawIdentifier, normalizedEmail]
      );

      if (userRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(400).json({ success: false, message: "Invalid or expired recovery code." });
      }

      const user = userRes.rows[0];
      if (
        !user.is_active ||
        !user.email ||
        !user.email_verified_at ||
        !user.password_reset_otp_hash ||
        !user.password_reset_otp_expires_at
      ) {
        await client.query("ROLLBACK");
        return res.status(400).json({ success: false, message: "Invalid or expired recovery code." });
      }

      if (new Date(user.password_reset_otp_expires_at).getTime() <= Date.now()) {
        await client.query(
          `UPDATE users
           SET password_reset_otp_hash = NULL,
               password_reset_otp_expires_at = NULL,
               password_reset_otp_attempts = 0
           WHERE id = $1`,
          [user.id]
        );
        await client.query("COMMIT");
        return res.status(400).json({ success: false, message: "Invalid or expired recovery code." });
      }

      if ((user.password_reset_otp_attempts || 0) >= OTP_MAX_ATTEMPTS) {
        await client.query("ROLLBACK");
        return res.status(400).json({ success: false, message: "Invalid or expired recovery code." });
      }

      if (!verifyOtpHash(otp, user.password_reset_otp_hash)) {
        const nextAttempts = (user.password_reset_otp_attempts || 0) + 1;
        const exhausted = nextAttempts >= OTP_MAX_ATTEMPTS;
        await client.query(
          `UPDATE users
           SET password_reset_otp_attempts = $1,
               password_reset_otp_hash = CASE WHEN $2 THEN NULL ELSE password_reset_otp_hash END,
               password_reset_otp_expires_at = CASE WHEN $2 THEN NULL ELSE password_reset_otp_expires_at END
           WHERE id = $3`,
          [nextAttempts, exhausted, user.id]
        );
        await client.query("COMMIT");
        return res.status(400).json({ success: false, message: "Invalid or expired recovery code." });
      }

      // Valid OTP: hash new password, clear all OTP state to NULL, and revoke active sessions
      const newHash = await bcrypt.hash(newPassword, 10);
      await client.query(
        `UPDATE users
         SET password_hash = $1,
             password_reset_otp_hash = NULL,
             password_reset_otp_expires_at = NULL,
             password_reset_otp_attempts = 0,
             password_reset_last_sent_at = NULL,
             token_version = token_version + 1,
             updated_at = NOW()
         WHERE id = $2`,
        [newHash, user.id]
      );

      await client.query(
        `INSERT INTO audit_events (actor_user_id, event_type, entity_type, entity_id, details)
         VALUES ($1, 'password_reset_via_otp', 'user', $1, '{}'::jsonb)`,
        [user.id]
      );

      await client.query("COMMIT");

      return res.json({
        success: true,
        message: "Password reset successfully. Please sign in with your new password.",
      });
    } catch (error) {
      try {
        await client.query("ROLLBACK");
      } catch (_) {}
      console.error("resetPassword error:", error);
      return res.status(500).json({ success: false, message: "Error resetting password" });
    } finally {
      client.release();
    }
  },
};

module.exports = AuthController;
