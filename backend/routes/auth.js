const express = require("express");
const router = express.Router();
const AuthController = require("../controllers/authController");
const authenticate = require("../middlewares/auth");

router.post("/register", AuthController.registerCustomer);
router.post("/register-owner", AuthController.registerOwner);
router.post("/login", AuthController.login);
router.get("/me", authenticate, AuthController.getMe);
router.put("/profile", authenticate, AuthController.updateProfile);

module.exports = router;
