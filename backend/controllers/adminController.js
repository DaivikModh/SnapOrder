const db = require("../config/db");
const NotificationService = require("../services/notificationService");

const AdminController = {
  // Get all restaurants with owner info
  getRestaurants: async (req, res) => {
    try {
      const { status } = req.query;
      let query = `
        SELECT r.*, u.name as owner_name, u.phone as owner_phone, u.email as owner_email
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
};

module.exports = AdminController;
