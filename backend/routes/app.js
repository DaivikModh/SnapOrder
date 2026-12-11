const express = require("express");
const router = express.Router();
const AppController = require("../controllers/appController");

// Public APK distribution endpoints (no authentication required)
router.get("/download", AppController.downloadApp);
router.get("/version", AppController.getAppVersion);

module.exports = router;
