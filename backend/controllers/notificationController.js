const NotificationService = require("../services/notificationService");

const NotificationController = {
  getNotifications: async (req, res) => {
    try {
      const unreadOnly = req.query.unread === "true";
      const limit = Math.min(100, Math.max(1, parseInt(req.query.limit, 10) || 50));
      const offset = Math.max(0, parseInt(req.query.offset, 10) || 0);

      const result = await NotificationService.getUserNotifications(null, {
        userId: req.user.id,
        unreadOnly,
        limit,
        offset,
      });

      return res.json({
        success: true,
        notifications: result.notifications,
        total: result.total,
        unread: result.unread,
      });
    } catch (error) {
      console.error("getNotifications error:", error);
      return res.status(500).json({ success: false, message: "Error fetching notifications" });
    }
  },

  markAsRead: async (req, res) => {
    try {
      const { id } = req.params;
      const updated = await NotificationService.markAsRead(null, {
        notificationId: id,
        userId: req.user.id,
      });

      if (!updated) {
        return res.status(404).json({ success: false, message: "Notification not found" });
      }

      return res.json({
        success: true,
        message: "Notification marked as read",
        notification: updated,
      });
    } catch (error) {
      console.error("markAsRead error:", error);
      return res.status(500).json({ success: false, message: "Error updating notification" });
    }
  },

  markAllAsRead: async (req, res) => {
    try {
      const result = await NotificationService.markAllAsRead(null, {
        userId: req.user.id,
      });

      return res.json({
        success: true,
        message: "All notifications marked as read",
        markedCount: result.markedCount,
      });
    } catch (error) {
      console.error("markAllAsRead error:", error);
      return res.status(500).json({ success: false, message: "Error updating notifications" });
    }
  },

  registerDeviceToken: async (req, res) => {
    try {
      const { token, platform = "android" } = req.body;
      if (!token || typeof token !== "string" || !token.trim()) {
        return res.status(400).json({ success: false, message: "Device token is required" });
      }

      const saved = await NotificationService.registerDeviceToken(null, {
        userId: req.user.id,
        token: token.trim(),
        platform,
      });

      return res.status(201).json({
        success: true,
        message: "Device token registered successfully",
        device_token: saved,
      });
    } catch (error) {
      console.error("registerDeviceToken error:", error);
      return res.status(500).json({ success: false, message: "Error registering device token" });
    }
  },
};

module.exports = NotificationController;
