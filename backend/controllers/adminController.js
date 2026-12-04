const bcrypt = require("bcrypt");
const db = require("../config/db");
const NotificationService = require("../services/notificationService");
const { safeUnlinkDiskPath, safeDeleteUploadIfUnreferenced } = require("../middlewares/upload");
const { normalizeEmail, isValidEmail } = require("../utils/validation");

const AdminController = {
  // Get all restaurants with owner info
  getRestaurants: async (req, res) => {
    try {
      const { status } = req.query;
      let query = `
        SELECT r.*, u.name as owner_name, u.phone as owner_phone, u.email as owner_email,
               u.email_verified_at as owner_email_verified_at, u.is_active as owner_is_active,
               u.avatar_url as owner_avatar_url
        FROM restaurants r
        JOIN users u ON u.id = r.owner_id
      `;
      const params = [];

      if (status) {
        query += ` WHERE r.approval_status = $1`;
        params.push(status);
      }

      query += ` ORDER BY r.created_at DESC`;

      const result = await db.query(query, params);
      return res.json({ success: true, data: result.rows });
    } catch (error) {
      console.error("Admin getRestaurants error:", error);
      return res.status(500).json({ success: false, message: "Error fetching restaurants" });
    }
  },

  // Approve restaurant
  approveRestaurant: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;
      const { verify_upi } = req.body;

      await client.query("BEGIN");

      let query = `
        UPDATE restaurants 
        SET approval_status = 'approved', approved_at = NOW(), updated_at = NOW()
      `;

      if (verify_upi) {
        query += `, upi_verification_status = 'verified', upi_verified_at = NOW()`;
      }

      query += ` WHERE id = $1 RETURNING *`;

      const result = await client.query(query, [id]);

      if (result.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Restaurant not found" });
      }

      // Record audit event
      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'restaurant_approved', 'restaurant', $2, $3)`,
        [req.user.id, id, JSON.stringify({ verify_upi: !!verify_upi })]
      );

      // Notify restaurant owner of onboarding approval
      try {
        await NotificationService.notifyRestaurantApproved(client, {
          restaurant: result.rows[0],
          ownerId: result.rows[0].owner_id,
        });
      } catch (notifErr) {
        console.error("Error notifying owner of approval:", notifErr);
      }

      await client.query("COMMIT");

      return res.json({
        success: true,
        message: "Restaurant approved successfully",
        restaurant: result.rows[0],
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Admin approveRestaurant error:", error);
      return res.status(500).json({ success: false, message: "Error approving restaurant" });
    } finally {
      client.release();
    }
  },

  // Reject / Suspend restaurant
  updateRestaurantStatus: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;
      const { status, reason } = req.body;

      if (!["rejected", "suspended", "approved", "pending"].includes(status)) {
        return res.status(400).json({ success: false, message: "Invalid status value" });
      }

      await client.query("BEGIN");

      const result = await client.query(
        `UPDATE restaurants SET approval_status = $1, updated_at = NOW() WHERE id = $2 RETURNING *`,
        [status, id]
      );

      if (result.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Restaurant not found" });
      }

      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'restaurant_status_updated', 'restaurant', $2, $3)`,
        [req.user.id, id, JSON.stringify({ new_status: status, reason })]
      );

      if (status === "approved") {
        try {
          await NotificationService.notifyRestaurantApproved(client, {
            restaurant: result.rows[0],
            ownerId: result.rows[0].owner_id,
          });
        } catch (notifErr) {
          console.error("Error notifying owner of status approval:", notifErr);
        }
      }

      await client.query("COMMIT");

      return res.json({
        success: true,
        message: `Restaurant status updated to ${status}`,
        restaurant: result.rows[0],
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Admin updateRestaurantStatus error:", error);
      return res.status(500).json({ success: false, message: "Error updating restaurant status" });
    } finally {
      client.release();
    }
  },

  // Verify / Reject UPI
  verifyUpi: async (req, res) => {
    try {
      const { id } = req.params;
      const { status } = req.body; // 'verified' or 'rejected'

      if (!["verified", "rejected"].includes(status)) {
        return res.status(400).json({ success: false, message: "Status must be 'verified' or 'rejected'" });
      }

      let q = `UPDATE restaurants SET upi_verification_status = $1, updated_at = NOW()`;
      if (status === "verified") {
        q += `, upi_verified_at = NOW()`;
      }
      q += ` WHERE id = $2 AND upi_id IS NOT NULL RETURNING *`;

      const result = await db.query(q, [status, id]);
      if (result.rowCount === 0) {
        return res.status(400).json({
          success: false,
          message: "Restaurant not found or does not have a UPI ID configured",
        });
      }

      return res.json({
        success: true,
        message: `UPI verification status updated to ${status}`,
        restaurant: result.rows[0],
      });
    } catch (error) {
      console.error("Admin verifyUpi error:", error);
      return res.status(500).json({ success: false, message: "Error verifying UPI" });
    }
  },

  // Platform Statistics
  getStats: async (req, res) => {
    try {
      const restStats = await db.query(`
        SELECT 
          COUNT(*) as total_restaurants,
          COUNT(*) FILTER (WHERE approval_status = 'approved') as approved_restaurants,
          COUNT(*) FILTER (WHERE approval_status = 'pending') as pending_restaurants
        FROM restaurants
      `);

      const userStats = await db.query(`
        SELECT 
          COUNT(*) FILTER (WHERE role = 'customer') as total_customers,
          COUNT(*) FILTER (WHERE role = 'owner') as total_owners
        FROM users
      `);

      const orderStats = await db.query(`
        SELECT 
          COUNT(*) as total_orders,
          COUNT(*) FILTER (WHERE order_status = 'delivered') as completed_orders,
          COUNT(*) FILTER (WHERE order_status = 'cancelled') as cancelled_orders,
          COALESCE(SUM(total_amount) FILTER (WHERE order_status = 'delivered'), 0) as total_delivered_volume
        FROM orders
      `);

      return res.json({
        success: true,
        stats: {
          restaurants: restStats.rows[0],
          users: userStats.rows[0],
          orders: orderStats.rows[0],
        },
      });
    } catch (error) {
      console.error("Admin getStats error:", error);
      return res.status(500).json({ success: false, message: "Error loading statistics" });
    }
  },

  // Edit restaurant & owner info (Admin privileged)
  updateRestaurantAndOwner: async (req, res) => {
    const restaurantId = parseInt(req.params.id, 10);
    if (isNaN(restaurantId) || restaurantId <= 0) {
      return res.status(400).json({ success: false, message: "Invalid restaurant ID" });
    }

    const client = await db.getClient();
    try {
      const {
        name,
        address,
        contact_phone,
        upi_id,
        upi_account_type,
        upi_verification_status,
        auto_upi_verification_enabled,
        approval_status,
        owner_name,
        owner_phone,
        owner_email,
      } = req.body;

      await client.query("BEGIN");

      const existingRes = await client.query(
        `SELECT r.*, u.id as owner_user_id, u.name as cur_owner_name, u.phone as cur_owner_phone, u.email as cur_owner_email
         FROM restaurants r
         JOIN users u ON u.id = r.owner_id
         WHERE r.id = $1 FOR UPDATE OF r`,
        [restaurantId]
      );

      if (existingRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Restaurant not found" });
      }

      const cur = existingRes.rows[0];
      const changedFields = [];

      // Validate & prepare restaurant updates
      const restUpdates = [];
      const restValues = [];
      let rIdx = 1;

      if (name !== undefined) {
        if (!String(name).trim()) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Restaurant name cannot be empty" });
        }
        restUpdates.push(`name = $${rIdx++}`);
        restValues.push(String(name).trim());
        changedFields.push("restaurant.name");
      }

      if (address !== undefined) {
        restUpdates.push(`address = $${rIdx++}`);
        restValues.push(address ? String(address).trim() : null);
        changedFields.push("restaurant.address");
      }

      if (contact_phone !== undefined) {
        if (!String(contact_phone).trim()) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Contact phone cannot be empty" });
        }
        restUpdates.push(`contact_phone = $${rIdx++}`);
        restValues.push(String(contact_phone).trim());
        changedFields.push("restaurant.contact_phone");
      }

      if (upi_id !== undefined) {
        const trimmedUpi = upi_id ? String(upi_id).trim() : null;
        if (trimmedUpi) {
          const vpaRegex = /^[\w.\-]+@[\w.\-]+$/;
          if (!vpaRegex.test(trimmedUpi)) {
            await client.query("ROLLBACK");
            return res.status(400).json({ success: false, message: "Invalid UPI ID format (e.g., username@bank)" });
          }
          const resolvedType = upi_account_type || cur.upi_account_type || "merchant";
          if (!["personal", "merchant"].includes(resolvedType)) {
            await client.query("ROLLBACK");
            return res.status(400).json({ success: false, message: "Invalid UPI account type" });
          }
          restUpdates.push(`upi_id = $${rIdx++}`);
          restValues.push(trimmedUpi);
          restUpdates.push(`upi_account_type = $${rIdx++}`);
          restValues.push(resolvedType);
        } else {
          restUpdates.push(`upi_id = NULL`);
          restUpdates.push(`upi_account_type = NULL`);
        }
        changedFields.push("restaurant.upi_id");
      } else if (upi_account_type !== undefined) {
        if (!["personal", "merchant"].includes(upi_account_type)) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Invalid UPI account type" });
        }
        if (cur.upi_id) {
          restUpdates.push(`upi_account_type = $${rIdx++}`);
          restValues.push(upi_account_type);
          changedFields.push("restaurant.upi_account_type");
        }
      }

      if (upi_verification_status !== undefined) {
        if (!["pending", "verified", "rejected"].includes(upi_verification_status)) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Invalid UPI verification status" });
        }
        restUpdates.push(`upi_verification_status = $${rIdx++}`);
        restValues.push(upi_verification_status);
        if (upi_verification_status === "verified") {
          restUpdates.push(`upi_verified_at = NOW()`);
        }
        changedFields.push("restaurant.upi_verification_status");
      }

      if (auto_upi_verification_enabled !== undefined) {
        restUpdates.push(`auto_upi_verification_enabled = $${rIdx++}`);
        restValues.push(Boolean(auto_upi_verification_enabled));
        changedFields.push("restaurant.auto_upi_verification_enabled");
      }

      if (approval_status !== undefined) {
        if (!["pending", "approved", "rejected", "suspended"].includes(approval_status)) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Invalid approval status" });
        }
        restUpdates.push(`approval_status = $${rIdx++}`);
        restValues.push(approval_status);
        if (approval_status === "approved") {
          restUpdates.push(`approved_at = COALESCE(approved_at, NOW())`);
        }
        changedFields.push("restaurant.approval_status");
      }

      if (restUpdates.length > 0) {
        restUpdates.push(`updated_at = NOW()`);
        restValues.push(restaurantId);
        await client.query(
          `UPDATE restaurants SET ${restUpdates.join(", ")} WHERE id = $${rIdx}`,
          restValues
        );
      }

      // Validate & prepare owner updates
      const userUpdates = [];
      const userValues = [];
      let uIdx = 1;

      if (owner_name !== undefined) {
        if (!String(owner_name).trim()) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Owner name cannot be empty" });
        }
        userUpdates.push(`name = $${uIdx++}`);
        userValues.push(String(owner_name).trim());
        changedFields.push("owner.name");
      }

      if (owner_phone !== undefined) {
        const trimmedPhone = String(owner_phone).trim();
        if (!trimmedPhone) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Owner phone cannot be empty" });
        }
        const dupPhone = await client.query(
          "SELECT id FROM users WHERE phone = $1 AND id <> $2",
          [trimmedPhone, cur.owner_user_id]
        );
        if (dupPhone.rowCount > 0) {
          await client.query("ROLLBACK");
          return res.status(409).json({ success: false, message: "Phone number already in use by another user" });
        }
        userUpdates.push(`phone = $${uIdx++}`);
        userValues.push(trimmedPhone);
        changedFields.push("owner.phone");
      }

      if (owner_email !== undefined) {
        const normalizedEmail = owner_email ? normalizeEmail(owner_email) : null;
        if (normalizedEmail) {
          if (!isValidEmail(normalizedEmail)) {
            await client.query("ROLLBACK");
            return res.status(400).json({ success: false, message: "Please enter a valid owner email address" });
          }
          const dupEmail = await client.query(
            "SELECT id FROM users WHERE LOWER(BTRIM(email)) = $1 AND id <> $2",
            [normalizedEmail, cur.owner_user_id]
          );
          if (dupEmail.rowCount > 0) {
            await client.query("ROLLBACK");
            return res.status(409).json({ success: false, message: "Email address already in use by another user" });
          }
          if (normalizedEmail !== normalizeEmail(cur.cur_owner_email || "")) {
            userUpdates.push(`email = $${uIdx++}`);
            userValues.push(normalizedEmail);
            userUpdates.push(`email_verified_at = NOW()`);
            changedFields.push("owner.email");
          }
        }
      }

      if (userUpdates.length > 0) {
        userUpdates.push(`updated_at = NOW()`);
        userValues.push(cur.owner_user_id);
        await client.query(
          `UPDATE users SET ${userUpdates.join(", ")} WHERE id = $${uIdx}`,
          userValues
        );
      }

      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'admin_restaurant_owner_updated', 'restaurant', $2, $3::jsonb)`,
        [
          req.user.id,
          restaurantId,
          JSON.stringify({ owner_id: cur.owner_user_id, changed_fields: changedFields }),
        ]
      );

      const refreshed = await client.query(
        `SELECT r.*, u.name as owner_name, u.phone as owner_phone, u.email as owner_email,
                u.email_verified_at as owner_email_verified_at, u.is_active as owner_is_active,
                u.avatar_url as owner_avatar_url
         FROM restaurants r
         JOIN users u ON u.id = r.owner_id
         WHERE r.id = $1`,
        [restaurantId]
      );

      await client.query("COMMIT");
      return res.json({
        success: true,
        message: "Restaurant and owner details updated successfully",
        restaurant: refreshed.rows[0],
      });
    } catch (error) {
      try {
        await client.query("ROLLBACK");
      } catch (_) {}
      if (error.code === "23505") {
        return res.status(409).json({ success: false, message: "Phone number or email is already in use" });
      }
      console.error("Admin updateRestaurantAndOwner error:", error);
      return res.status(500).json({ success: false, message: "Error updating restaurant and owner details" });
    } finally {
      client.release();
    }
  },

  uploadRestaurantPhoto: async (req, res) => {
    const restaurantId = parseInt(req.params.id, 10);
    if (!req.file) {
      return res.status(400).json({ success: false, message: "No photo provided" });
    }
    const newPhotoUrl = `/uploads/restaurants/${req.file.filename}`;
    try {
      const restRes = await db.query("SELECT id, owner_id, photo_url FROM restaurants WHERE id = $1", [restaurantId]);
      if (restRes.rowCount === 0) {
        safeUnlinkDiskPath(req.file.path);
        return res.status(404).json({ success: false, message: "Restaurant not found" });
      }
      const oldPhoto = restRes.rows[0].photo_url;
      await db.query("UPDATE restaurants SET photo_url = $1, updated_at = NOW() WHERE id = $2", [
        newPhotoUrl,
        restaurantId,
      ]);
      if (oldPhoto && oldPhoto !== newPhotoUrl) {
        await safeDeleteUploadIfUnreferenced(db, oldPhoto);
      }
      await db.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'admin_restaurant_photo_updated', 'restaurant', $2, $3::jsonb)`,
        [req.user.id, restaurantId, JSON.stringify({ changed_fields: ["restaurant.photo_url"] })]
      );
      return res.json({ success: true, photo_url: newPhotoUrl });
    } catch (error) {
      safeUnlinkDiskPath(req.file.path);
      console.error("Admin uploadRestaurantPhoto error:", error);
      return res.status(500).json({ success: false, message: "Error uploading restaurant photo" });
    }
  },

  deleteRestaurantPhoto: async (req, res) => {
    const restaurantId = parseInt(req.params.id, 10);
    try {
      const restRes = await db.query("SELECT id, photo_url FROM restaurants WHERE id = $1", [restaurantId]);
      if (restRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Restaurant not found" });
      }
      const oldPhoto = restRes.rows[0].photo_url;
      await db.query("UPDATE restaurants SET photo_url = NULL, updated_at = NOW() WHERE id = $1", [restaurantId]);
      if (oldPhoto) {
        await safeDeleteUploadIfUnreferenced(db, oldPhoto);
      }
      await db.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'admin_restaurant_photo_removed', 'restaurant', $2, $3::jsonb)`,
        [req.user.id, restaurantId, JSON.stringify({ changed_fields: ["restaurant.photo_url"] })]
      );
      return res.json({ success: true, message: "Restaurant photo removed" });
    } catch (error) {
      console.error("Admin deleteRestaurantPhoto error:", error);
      return res.status(500).json({ success: false, message: "Error removing restaurant photo" });
    }
  },

  // Privileged owner password reset (no old password required; revokes owner sessions)
  resetOwnerPassword: async (req, res) => {
    const restaurantId = parseInt(req.params.id, 10);
    if (isNaN(restaurantId) || restaurantId <= 0) {
      return res.status(400).json({ success: false, message: "Invalid restaurant ID" });
    }

    const { new_password } = req.body;
    if (!new_password || String(new_password).length < 6) {
      return res.status(400).json({
        success: false,
        message: "New password must be at least 6 characters",
      });
    }

    const client = await db.getClient();
    try {
      await client.query("BEGIN");
      const restRes = await client.query(
        "SELECT id, owner_id FROM restaurants WHERE id = $1",
        [restaurantId]
      );
      if (restRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Restaurant not found" });
      }
      const ownerId = restRes.rows[0].owner_id;
      const newHash = await bcrypt.hash(String(new_password), 10);

      await client.query(
        `UPDATE users
         SET password_hash = $1,
             token_version = token_version + 1,
             password_reset_otp_hash = NULL,
             password_reset_otp_expires_at = NULL,
             password_reset_otp_attempts = 0,
             updated_at = NOW()
         WHERE id = $2`,
        [newHash, ownerId]
      );

      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'admin_reset_owner_password', 'user', $3, $4::jsonb)`,
        [
          req.user.id,
          restaurantId,
          ownerId,
          JSON.stringify({ restaurant_id: restaurantId, owner_id: ownerId, changed_fields: ["password_hash", "token_version"] }),
        ]
      );

      await client.query("COMMIT");
      return res.json({
        success: true,
        message: "Owner password reset successfully. Active owner sessions have been revoked.",
      });
    } catch (error) {
      try {
        await client.query("ROLLBACK");
      } catch (_) {}
      console.error("Admin resetOwnerPassword error:", error);
      return res.status(500).json({ success: false, message: "Error resetting owner password" });
    } finally {
      client.release();
    }
  },
};

module.exports = AdminController;
