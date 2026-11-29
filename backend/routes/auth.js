const express = require("express");
const router = express.Router();
const AuthController = require("../controllers/authController");
const authenticate = require("../middlewares/auth");
const { avatarUpload } = require("../middlewares/upload");

router.post("/avatar", (req, res) => {
  avatarUpload.single("avatar")(req, res, (err) => {
    if (err) {
      return res.status(400).json({ success: false, message: err.message });
    }
    if (!req.file) {
      return res.status(400).json({ success: false, message: "No avatar image provided" });
    }
    const avatarUrl = `/uploads/avatars/${req.file.filename}`;
    return res.status(201).json({ success: true, avatar_url: avatarUrl });
  });
});

router.post("/register", AuthController.registerCustomer);
router.post("/register-owner", AuthController.registerOwner);
router.post("/login", AuthController.login);
router.get("/me", authenticate, AuthController.getMe);
router.put("/profile", authenticate, AuthController.updateProfile);

module.exports = router;
