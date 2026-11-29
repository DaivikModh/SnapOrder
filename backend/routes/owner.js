const express = require("express");
const router = express.Router();
const OwnerController = require("../controllers/ownerController");
const authenticate = require("../middlewares/auth");
const { requireOwner } = require("../middlewares/roles");
const { dishUpload } = require("../middlewares/upload");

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
router.delete("/catalogue/:id", OwnerController.deleteFoodItem);
router.patch("/catalogue/:id/visibility", OwnerController.toggleFoodItemVisibility);
router.post("/catalogue/:id/photo", (req, res) => {
  dishUpload.single("photo")(req, res, (err) => {
    if (err) {
      return res.status(400).json({ success: false, message: err.message });
    }
    OwnerController.uploadDishPhoto(req, res);
  });
});
router.delete("/catalogue/:id/photo", OwnerController.deleteDishPhoto);

// Thali Templates
router.get("/templates", OwnerController.getTemplates);
router.get("/templates/:id", OwnerController.getTemplateById);
router.post("/templates", OwnerController.createTemplate);
router.put("/templates/:id", OwnerController.updateTemplate);

// Daily Menus
router.get("/menus", OwnerController.getDailyMenus);
router.get("/menus/history", OwnerController.getMenuHistory);
router.get("/menus/date/:date", OwnerController.getDailyMenuByDate);
router.get("/menus/:id", OwnerController.getDailyMenuById);
router.post("/menus/draft", OwnerController.createDailyMenuDraft);
router.put("/menus/:id", OwnerController.updateDailyMenu);
router.post("/menus/:id/publish", OwnerController.publishDailyMenu);
router.post("/menus/:id/unpublish", OwnerController.unpublishDailyMenu);
router.delete("/menus/:id", OwnerController.deleteDailyMenuDraft);

// Customers
router.get("/customers", OwnerController.getCustomers);

// Orders & Delivery Actions
router.get("/orders", OwnerController.getOrders);
router.post("/orders/manual", OwnerController.createManualOrder);
router.post("/orders/:id/deliver-cod", OwnerController.deliverCodOrder);
router.post("/orders/:id/deliver", OwnerController.deliverOnlineOrder);
router.post("/orders/:id/verify-upi", OwnerController.verifyUpiPayment);
router.post("/upi-notification-event", OwnerController.processUpiNotificationEvent);
router.post("/orders/:id/cancel", OwnerController.cancelOrder);
router.post("/orders/:id/revive", OwnerController.reviveOrder);

// Daily Reports
router.get("/reports", OwnerController.getDailyReports);
router.get("/reports/daily", OwnerController.getDailyReports);
router.get("/reports/orders", OwnerController.getOrders);

module.exports = router;
