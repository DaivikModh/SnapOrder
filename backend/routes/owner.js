const express = require("express");
const router = express.Router();
const OwnerController = require("../controllers/ownerController");
const authenticate = require("../middlewares/auth");
const {
  requireOwnerOrStaff,
  requireOwnerOnly,
  requireManagerOrAbove,
  requireRiderOrAbove,
} = require("../middlewares/roles");
const { dishUpload, avatarUpload } = require("../middlewares/upload");

router.use(authenticate, requireOwnerOrStaff);

// Profile
router.get("/restaurant", OwnerController.getRestaurant);
router.put("/restaurant", requireOwnerOnly, OwnerController.updateRestaurant);

// Restaurant photo
router.post("/restaurant/photo", requireOwnerOnly, (req, res) => {
  avatarUpload.single("photo")(req, res, (err) => {
    if (err) return res.status(400).json({ success: false, message: err.message });
    OwnerController.uploadRestaurantPhoto(req, res);
  });
});
router.delete("/restaurant/photo", requireOwnerOnly, OwnerController.deleteRestaurantPhoto);

// Addon Categories (Manager or Owner)
router.get("/addon-categories", requireManagerOrAbove, OwnerController.getAddonCategories);
router.post("/addon-categories", requireManagerOrAbove, OwnerController.createAddonCategory);
router.put("/addon-categories/:id", requireManagerOrAbove, OwnerController.updateAddonCategory);
router.delete("/addon-categories/:id", requireManagerOrAbove, OwnerController.deleteAddonCategory);
router.patch("/addon-categories/:id/visibility", requireManagerOrAbove, OwnerController.toggleAddonCategoryVisibility);

// Categories
router.get("/categories", requireManagerOrAbove, OwnerController.getCategories);
router.post("/categories", requireManagerOrAbove, OwnerController.createCategory);

// Catalogue items / Add-ons (Manager or Owner)
router.get("/catalogue", requireManagerOrAbove, OwnerController.getCatalogue);
router.post("/catalogue", requireManagerOrAbove, OwnerController.createFoodItem);
router.put("/catalogue/:id", requireManagerOrAbove, OwnerController.updateFoodItem);
router.delete("/catalogue/:id", requireManagerOrAbove, OwnerController.deleteFoodItem);
router.patch("/catalogue/:id/visibility", requireManagerOrAbove, OwnerController.toggleFoodItemVisibility);
router.post("/catalogue/:id/photo", requireManagerOrAbove, (req, res) => {
  dishUpload.single("photo")(req, res, (err) => {
    if (err) {
      return res.status(400).json({ success: false, message: err.message });
    }
    OwnerController.uploadDishPhoto(req, res);
  });
});
router.delete("/catalogue/:id/photo", requireManagerOrAbove, OwnerController.deleteDishPhoto);

// Thali Templates (Manager or Owner)
router.get("/templates", requireManagerOrAbove, OwnerController.getTemplates);
router.get("/templates/:id", requireManagerOrAbove, OwnerController.getTemplateById);
router.post("/templates", requireManagerOrAbove, OwnerController.createTemplate);
router.put("/templates/:id", requireManagerOrAbove, OwnerController.updateTemplate);

// Daily Menus (Manager or Owner)
router.get("/menus", requireManagerOrAbove, OwnerController.getDailyMenus);
router.get("/menus/history", requireManagerOrAbove, OwnerController.getMenuHistory);
router.get("/menus/date/:date", requireManagerOrAbove, OwnerController.getDailyMenuByDate);
router.get("/menus/:id", requireManagerOrAbove, OwnerController.getDailyMenuById);
router.post("/menus/draft", requireManagerOrAbove, OwnerController.createDailyMenuDraft);
router.put("/menus/:id", requireManagerOrAbove, OwnerController.updateDailyMenu);
router.post("/menus/:id/publish", requireManagerOrAbove, OwnerController.publishDailyMenu);
router.post("/menus/:id/unpublish", requireManagerOrAbove, OwnerController.unpublishDailyMenu);
router.delete("/menus/:id", requireManagerOrAbove, OwnerController.deleteDailyMenuDraft);

// Customers & Manage Customers (Manager or Owner)
router.get("/customers", requireManagerOrAbove, OwnerController.getCustomers);
router.get("/customers/:customerId/details", requireManagerOrAbove, OwnerController.getCustomerDetails);
router.post("/customers/:customerId/collect-payment", requireManagerOrAbove, OwnerController.collectCustomerPayment);

// Orders & Delivery Actions (Rider, Manager, Owner)
router.get("/orders", requireRiderOrAbove, OwnerController.getOrders);
router.post("/orders/manual", requireManagerOrAbove, OwnerController.createManualOrder);
router.post("/orders/:id/deliver-cod", requireRiderOrAbove, OwnerController.deliverCodOrder);
router.post("/orders/:id/deliver-pending", requireRiderOrAbove, OwnerController.deliverPendingOrder);
router.post("/orders/:id/deliver", requireRiderOrAbove, OwnerController.deliverOnlineOrder);
router.post("/orders/:id/verify-upi", requireRiderOrAbove, OwnerController.verifyUpiPayment);
router.post("/upi-notification-event", requireOwnerOnly, OwnerController.processUpiNotificationEvent);
router.post("/orders/:id/cancel", requireManagerOrAbove, OwnerController.cancelOrder);
router.post("/orders/:id/revive", requireManagerOrAbove, OwnerController.reviveOrder);

// Staff Management (Owner only)
router.get("/staff", requireOwnerOnly, OwnerController.getStaff);
router.post("/staff", requireOwnerOnly, OwnerController.createStaff);
router.put("/staff/:id", requireOwnerOnly, OwnerController.updateStaff);
router.patch("/staff/:id/deactivate", requireOwnerOnly, OwnerController.deactivateStaff);
router.patch("/staff/:id/activate", requireOwnerOnly, OwnerController.activateStaff);

// Daily Reports (Manager or Owner)
router.get("/reports", requireManagerOrAbove, OwnerController.getDailyReports);
router.get("/reports/daily", requireManagerOrAbove, OwnerController.getDailyReports);
router.get("/reports/orders", requireManagerOrAbove, OwnerController.getOrders);

module.exports = router;

