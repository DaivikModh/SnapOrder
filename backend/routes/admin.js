const express = require("express");
const router = express.Router();
const AdminController = require("../controllers/adminController");
const authenticate = require("../middlewares/auth");
const { requireAdmin } = require("../middlewares/roles");
const { restaurantUpload, handleSingleImageUpload } = require("../middlewares/upload");

router.use(authenticate, requireAdmin);

router.get("/restaurants", AdminController.getRestaurants);
router.put("/restaurants/:id", AdminController.updateRestaurantAndOwner);
router.post(
  "/restaurants/:id/photo",
  handleSingleImageUpload(restaurantUpload, "photo", AdminController.uploadRestaurantPhoto)
);
router.delete("/restaurants/:id/photo", AdminController.deleteRestaurantPhoto);
router.post("/restaurants/:id/reset-owner-password", AdminController.resetOwnerPassword);
router.post("/restaurants/:id/approve", AdminController.approveRestaurant);
router.post("/restaurants/:id/status", AdminController.updateRestaurantStatus);
router.post("/restaurants/:id/verify-upi", AdminController.verifyUpi);
router.get("/stats", AdminController.getStats);

module.exports = router;
