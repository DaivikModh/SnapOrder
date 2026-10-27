const express = require("express");
const router = express.Router();
const OwnerController = require("../controllers/ownerController");
const authenticate = require("../middlewares/auth");
const { requireOwner } = require("../middlewares/roles");

router.use(authenticate, requireOwner);

// Profile
router.get("/restaurant", OwnerController.getRestaurant);
router.put("/restaurant", OwnerController.updateRestaurant);

// Categories
router.get("/categories", OwnerController.getCategories);
router.post("/categories", OwnerController.createCategory);

// Catalogue items / Add-ons
router.get("/catalogue", OwnerController.getCatalogue);
router.post("/catalogue", OwnerController.createFoodItem);
router.put("/catalogue/:id", OwnerController.updateFoodItem);

// Thali Templates
router.get("/templates", OwnerController.getTemplates);
router.post("/templates", OwnerController.createTemplate);

// Daily Menus
router.get("/menus", OwnerController.getDailyMenus);
router.get("/menus/date/:date", OwnerController.getDailyMenuByDate);
router.post("/menus/draft", OwnerController.createDailyMenuDraft);
router.post("/menus/:id/publish", OwnerController.publishDailyMenu);

// Orders & Delivery Actions
router.get("/orders", OwnerController.getOrders);
router.post("/orders/:id/deliver-cod", OwnerController.deliverCodOrder);
router.post("/orders/:id/deliver", OwnerController.deliverOnlineOrder);
router.post("/orders/:id/verify-upi", OwnerController.verifyUpiPayment);
router.post("/orders/:id/cancel", OwnerController.cancelOrder);

// Daily Reports
router.get("/reports/daily", OwnerController.getDailyReports);

module.exports = router;
