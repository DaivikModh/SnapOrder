const express = require("express");
const router = express.Router();
const AdminController = require("../controllers/adminController");
const authenticate = require("../middlewares/auth");
const { requireAdmin } = require("../middlewares/roles");

router.use(authenticate, requireAdmin);

router.get("/restaurants", AdminController.getRestaurants);
router.post("/restaurants/:id/approve", AdminController.approveRestaurant);
router.post("/restaurants/:id/status", AdminController.updateRestaurantStatus);
router.post("/restaurants/:id/verify-upi", AdminController.verifyUpi);
router.get("/stats", AdminController.getStats);

module.exports = router;
