const db = require("../config/db");

const requireRole = (...allowedRoles) => {
  return (req, res, next) => {
    if (!req.user || !allowedRoles.includes(req.user.role)) {
      return res.status(403).json({
        success: false,
        message: "Forbidden: You do not have permission to access this resource",
      });
    }
    next();
  };
};

const requireOwner = async (req, res, next) => {
  if (!req.user || req.user.role !== "owner") {
    return res.status(403).json({ success: false, message: "Forbidden: Owner access required" });
  }

  try {
    const resRest = await db.query(
      `SELECT * FROM restaurants WHERE owner_id = $1`,
      [req.user.id]
    );

    if (resRest.rowCount === 0) {
      return res.status(404).json({
        success: false,
        message: "No restaurant found associated with this owner account",
      });
    }

    req.restaurant = resRest.rows[0];
    next();
  } catch (error) {
    console.error("Owner tenant middleware error:", error);
    return res.status(500).json({ success: false, message: "Internal server error" });
  }
};

// Middleware for owner OR staff (rider/manager) — loads the restaurant via restaurant_staff
const requireOwnerOrStaff = async (req, res, next) => {
  const role = req.user?.role;
  if (!role) return res.status(403).json({ success: false, message: "Forbidden" });

  try {
    if (role === "owner") {
      const resRest = await db.query(`SELECT * FROM restaurants WHERE owner_id = $1`, [req.user.id]);
      if (resRest.rowCount === 0) return res.status(404).json({ success: false, message: "No restaurant found" });
      req.restaurant = resRest.rows[0];
      req.staffRole = "owner";
      return next();
    }
    if (role === "rider" || role === "manager") {
      const resStaff = await db.query(
        `SELECT r.*, rs.role as staff_role, rs.is_active as staff_active 
         FROM restaurant_staff rs 
         JOIN restaurants r ON r.id = rs.restaurant_id 
         WHERE rs.user_id = $1 AND rs.is_active = TRUE`,
        [req.user.id]
      );
      if (resStaff.rowCount === 0) return res.status(403).json({ success: false, message: "Forbidden: No active staff record found" });
      req.restaurant = resStaff.rows[0];
      req.staffRole = role;
      return next();
    }
    return res.status(403).json({ success: false, message: "Forbidden" });
  } catch (error) {
    console.error("requireOwnerOrStaff error:", error);
    return res.status(500).json({ success: false, message: "Internal server error" });
  }
};

const requireOwnerOnly = (req, res, next) => {
  if (req.user?.role !== "owner") {
    return res.status(403).json({ success: false, message: "Forbidden: Owner access required" });
  }
  next();
};

const requireManagerOrAbove = (req, res, next) => {
  if (!["owner", "manager"].includes(req.user?.role)) {
    return res.status(403).json({ success: false, message: "Forbidden: Manager or Owner access required" });
  }
  next();
};

const requireRiderOrAbove = (req, res, next) => {
  if (!["owner", "manager", "rider"].includes(req.user?.role)) {
    return res.status(403).json({ success: false, message: "Forbidden: Staff or Owner access required" });
  }
  next();
};

const requireAdmin = (req, res, next) => {
  if (!req.user || req.user.role !== "admin") {
    return res.status(403).json({ success: false, message: "Forbidden: Admin access required" });
  }
  next();
};

const requireCustomer = async (req, res, next) => {
  if (!req.user || req.user.role !== "customer") {
    return res.status(403).json({ success: false, message: "Forbidden: Customer access required" });
  }

  try {
    const resCust = await db.query(
      `SELECT cp.*, r.name as restaurant_name, r.approval_status as restaurant_status, r.contact_phone as restaurant_phone, r.upi_id as restaurant_upi
       FROM customer_profiles cp
       LEFT JOIN restaurants r ON r.id = cp.restaurant_id
       WHERE cp.user_id = $1`,
      [req.user.id]
    );

    req.customerProfile = resCust.rowCount > 0 ? resCust.rows[0] : null;
    next();
  } catch (error) {
    console.error("Customer profile middleware error:", error);
    return res.status(500).json({ success: false, message: "Internal server error" });
  }
};

module.exports = {
  requireRole,
  requireOwner,
  requireOwnerOrStaff,
  requireOwnerOnly,
  requireManagerOrAbove,
  requireRiderOrAbove,
  requireAdmin,
  requireCustomer,
};

