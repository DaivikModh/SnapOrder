const jwt = require("jsonwebtoken");
const db = require("../config/db");

const authenticate = async (req, res, next) => {
  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith("Bearer ")) {
      return res.status(401).json({ success: false, message: "Authentication required" });
    }

    const token = authHeader.split(" ")[1];
    let decoded;
    try {
      decoded = jwt.verify(token, process.env.JWT_SECRET || "fallback_secret");
    } catch (err) {
      return res.status(401).json({ success: false, message: "Invalid or expired token" });
    }

    const result = await db.query(
      `SELECT id, name, phone, email, email_verified_at, role, preferred_language, avatar_url, is_active, token_version 
       FROM users WHERE id = $1`,
      [decoded.userId]
    );

    if (result.rowCount === 0) {
      return res.status(401).json({ success: false, message: "User account not found" });
    }

    const user = result.rows[0];
    if (!user.is_active) {
      return res.status(403).json({ success: false, message: "Account has been deactivated" });
    }

    const tokenVer = decoded.tokenVersion ?? 0;
    const currentVer = user.token_version ?? 0;
    if (tokenVer !== currentVer) {
      return res.status(401).json({ success: false, message: "Session expired. Please sign in again." });
    }

    req.user = user;
    next();
  } catch (error) {
    console.error("Auth middleware error:", error);
    return res.status(500).json({ success: false, message: "Internal server error" });
  }
};

module.exports = authenticate;
