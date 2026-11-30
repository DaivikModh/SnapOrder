const bcrypt = require("bcrypt");
const jwt = require("jsonwebtoken");
const db = require("../config/db");
const NotificationService = require("../services/notificationService");

const JWT_SECRET = process.env.JWT_SECRET || "fallback_secret";

const generateToken = (userId, role) => {
  return jwt.sign({ userId, role }, JWT_SECRET, { expiresIn: "30d" });
};

const AuthController = {
  // Register Customer
  registerCustomer: async (req, res) => {
    const client = await db.getClient();
    try {
      const { name, phone, password, preferred_language, restaurant_id, address_line, landmark, avatar_url } = req.body;

      if (!name || !phone || !password) {
        return res.status(400).json({
          success: false,
          message: "Name, phone number, and password are required",
        });
      }

      // Check existing phone
      const existing = await client.query("SELECT id FROM users WHERE phone = $1", [phone]);
      if (existing.rowCount > 0) {
        return res.status(409).json({
          success: false,
          message: "An account with this phone number already exists",
        });
      }

      await client.query("BEGIN");

      const passwordHash = await bcrypt.hash(password, 10);
      const lang = ["en", "hi", "gu"].includes(preferred_language) ? preferred_language : "en";

      const userRes = await client.query(
        `INSERT INTO users (name, phone, password_hash, role, preferred_language, avatar_url)
         VALUES ($1, $2, $3, 'customer', $4, $5)
         RETURNING id, name, phone, role, preferred_language, avatar_url`,
        [name.trim(), phone.trim(), passwordHash, lang, avatar_url ? avatar_url.trim() : null]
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

      const token = generateToken(user.id, user.role);

      return res.status(201).json({
        success: true,
        message: "Customer registered successfully",
        token,
        user,
        linked_restaurant_id: targetRestaurantId,
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Register customer error:", error);
      return res.status(500).json({ success: false, message: "Error registering customer account" });
    } finally {
      client.release();
    }
  },

  // Register Restaurant Owner (Pending admin approval)
  registerOwner: async (req, res) => {
    const client = await db.getClient();
    try {
      const {
        name,
        phone,
        password,
        preferred_language,
        restaurant_name,
        restaurant_address,
        restaurant_phone,
        upi_id,
        upi_account_type,
        avatar_url,
        auto_upi_verification_enabled,
      } = req.body;

      if (!name || !phone || !password || !restaurant_name || !restaurant_phone) {
        return res.status(400).json({
          success: false,
          message: "Owner name, phone, password, restaurant name, and restaurant contact phone are required",
        });
      }

      const existing = await client.query("SELECT id FROM users WHERE phone = $1", [phone]);
      if (existing.rowCount > 0) {
        return res.status(409).json({
          success: false,
          message: "An account with this phone number already exists",
        });
      }

      if (upi_id && !["personal", "merchant"].includes(upi_account_type)) {
        return res.status(400).json({
          success: false,
          message: "UPI account type must be either 'personal' or 'merchant'",
        });
      }

      await client.query("BEGIN");

      const passwordHash = await bcrypt.hash(password, 10);
      const lang = ["en", "hi", "gu"].includes(preferred_language) ? preferred_language : "en";

      const userRes = await client.query(
        `INSERT INTO users (name, phone, password_hash, role, preferred_language, avatar_url)
         VALUES ($1, $2, $3, 'owner', $4, $5)
         RETURNING id, name, phone, role, preferred_language, avatar_url`,
        [name.trim(), phone.trim(), passwordHash, lang, avatar_url ? avatar_url.trim() : null]
      );
      const user = userRes.rows[0];

      const restRes = await client.query(
        `INSERT INTO restaurants 
          (owner_id, name, address, contact_phone, approval_status, upi_id, upi_account_type, upi_verification_status, auto_upi_verification_enabled)
         VALUES ($1, $2, $3, $4, 'pending', $5, $6, 'pending', $7)
         RETURNING *`,
        [
          user.id,
          restaurant_name.trim(),
          restaurant_address ? restaurant_address.trim() : null,
          restaurant_phone.trim(),
          upi_id ? upi_id.trim() : null,
          upi_account_type || null,
          Boolean(auto_upi_verification_enabled),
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

      const token = generateToken(user.id, user.role);

      return res.status(201).json({
        success: true,
        message: "Restaurant owner account created. Restaurant is pending platform administrator approval.",
        token,
        user,
        restaurant,
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Register owner error:", error);
      return res.status(500).json({ success: false, message: "Error registering restaurant owner" });
    } finally {
      client.release();
    }
  },

  // Login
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
        `SELECT id, name, phone, email, password_hash, role, preferred_language, avatar_url, is_active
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

      delete user.password_hash;
      const token = generateToken(user.id, user.role);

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
          `SELECT cp.*, r.name as restaurant_name, r.approval_status as restaurant_status, r.contact_phone as restaurant_phone, r.upi_id as restaurant_upi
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
      const user = req.user;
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
          `SELECT cp.*, r.name as restaurant_name, r.approval_status as restaurant_status, r.contact_phone as restaurant_phone, r.upi_id as restaurant_upi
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

  // Update profile
  updateProfile: async (req, res) => {
    try {
      const { name, preferred_language, avatar_url } = req.body;
      const updates = [];
      const values = [];
      let idx = 1;

      if (name) {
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

      if (updates.length === 0) {
        return res.json({ success: true, user: req.user });
      }

      updates.push(`updated_at = NOW()`);
      values.push(req.user.id);

      const q = `UPDATE users SET ${updates.join(", ")} WHERE id = $${idx} RETURNING id, name, phone, role, preferred_language, avatar_url`;
      const result = await db.query(q, values);

      return res.json({
        success: true,
        message: "Profile updated successfully",
        user: result.rows[0],
      });
    } catch (error) {
      console.error("Update profile error:", error);
      return res.status(500).json({ success: false, message: "Error updating profile" });
    }
  },
};

module.exports = AuthController;
