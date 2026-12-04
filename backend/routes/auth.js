const express = require("express");
const router = express.Router();
const AuthController = require("../controllers/authController");
const authenticate = require("../middlewares/auth");
const {
  avatarUpload,
  registrationUpload,
  handleSingleImageUpload,
  validateRequestImages,
  formatMulterError,
} = require("../middlewares/upload");

// Simple in-memory IP rate limiter for public recovery endpoints
const recoveryHits = new Map();
function recoveryRateLimit(maxHits = 15, windowMs = 15 * 60 * 1000) {
  return (req, res, next) => {
    const ip = req.ip || req.socket?.remoteAddress || "unknown";
    const now = Date.now();
    const record = recoveryHits.get(ip);
    if (!record || now - record.start > windowMs) {
      recoveryHits.set(ip, { count: 1, start: now });
      return next();
    }
    record.count += 1;
    if (record.count > maxHits) {
      return res.status(429).json({
        success: false,
        message: "Too many recovery requests. Please try again later.",
      });
    }
    return next();
  };
}

// Unauthenticated pre-registration avatar upload (kept for backwards compatibility)
router.post(
  "/avatar",
  handleSingleImageUpload(avatarUpload, "avatar", (req, res) => {
    if (!req.file) {
      return res.status(400).json({ success: false, message: "No avatar image provided" });
    }
    const avatarUrl = `/uploads/avatars/${req.file.filename}`;
    return res.status(201).json({ success: true, avatar_url: avatarUrl });
  })
);

// Authenticated avatar upload/delete for signed-in users (customer, owner, staff, admin)
router.post(
  "/profile/avatar",
  authenticate,
  handleSingleImageUpload(avatarUpload, "avatar", AuthController.uploadProfileAvatar)
);
router.delete("/profile/avatar", authenticate, AuthController.deleteProfileAvatar);

router.post("/register", AuthController.registerCustomer);

// Supports both application/json and multipart/form-data (optional restaurant_photo and avatar)
router.post(
  "/register-owner",
  (req, res, next) => {
    if (req.is("multipart/form-data")) {
      return registrationUpload.fields([
        { name: "restaurant_photo", maxCount: 1 },
        { name: "avatar", maxCount: 1 },
      ])(req, res, (err) => {
        if (err) {
          return res.status(400).json({ success: false, message: formatMulterError(err) });
        }
        const magicErr = validateRequestImages(req);
        if (magicErr) {
          return res.status(400).json({ success: false, message: magicErr });
        }
        return next();
      });
    }
    return next();
  },
  AuthController.registerOwner
);

router.post("/login", AuthController.login);
router.get("/me", authenticate, AuthController.getMe);
router.put("/profile", authenticate, AuthController.updateProfile);

// Email verification OTP (for adding/changing email in Edit Profile)
router.post("/email/send-otp", authenticate, AuthController.sendEmailVerificationOtp);
router.post("/email/verify-otp", authenticate, AuthController.verifyEmailOtp);

// Forgot Password with email OTP (all roles)
router.post("/forgot-password", recoveryRateLimit(15, 15 * 60 * 1000), AuthController.forgotPassword);
router.post("/reset-password", recoveryRateLimit(15, 15 * 60 * 1000), AuthController.resetPassword);

module.exports = router;
