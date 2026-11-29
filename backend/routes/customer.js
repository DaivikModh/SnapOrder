const express = require("express");
const router = express.Router();
const CustomerController = require("../controllers/customerController");
const authenticate = require("../middlewares/auth");
const { requireCustomer } = require("../middlewares/roles");

router.use(authenticate, requireCustomer);

// Restaurant linking
router.get("/restaurant", CustomerController.getLinkedRestaurant);
router.get("/approved-restaurants", CustomerController.getApprovedRestaurants);
router.post("/link-restaurant", CustomerController.linkRestaurant);

// Addresses
router.get("/addresses", CustomerController.getAddresses);
router.post("/addresses", CustomerController.addAddress);
router.put("/addresses/:id", CustomerController.updateAddress);
router.delete("/addresses/:id", CustomerController.deleteAddress);

// Menu & Ordering
router.get("/menu/today", CustomerController.getTodayMenu);
router.post("/orders", CustomerController.placeOrder);
router.get("/orders", CustomerController.getOrders);
router.get("/orders/:id", CustomerController.getOrderById);
router.post("/orders/:id/verify-payment", CustomerController.confirmUpiPayment);

module.exports = router;
