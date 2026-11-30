const db = require("../config/db");

const NOTIFICATION_TEMPLATES = {
  order_placed_customer: {
    en: {
      title: "Order Placed Successfully",
      body: (data) => `Your order #${data.orderId} with ${data.restaurantName} for ₹${data.totalAmount} has been placed.`,
    },
    hi: {
      title: "ऑर्डर सफलतापूर्वक दर्ज",
      body: (data) => `${data.restaurantName} के साथ आपका ऑर्डर #${data.orderId} (₹${data.totalAmount}) दर्ज हो गया है।`,
    },
    gu: {
      title: "ઓર્ડર સફળતાપૂર્વક મૂકાયો",
      body: (data) => `${data.restaurantName} સાથે તમારો ઓર્ડર #${data.orderId} (₹${data.totalAmount}) સફળતાપૂર્વક મુકાઈ ગયો છે.`,
    },
  },
  order_placed_owner: {
    en: {
      title: "New Incoming Order",
      body: (data) => `New order #${data.orderId} received for ₹${data.totalAmount} (${data.paymentMethod.toUpperCase()}).`,
    },
    hi: {
      title: "नया ऑर्डर प्राप्त हुआ",
      body: (data) => `₹${data.totalAmount} (${data.paymentMethod.toUpperCase()}) का नया ऑर्डर #${data.orderId} प्राप्त हुआ है।`,
    },
    gu: {
      title: "નવો ઓર્ડર મળ્યો",
      body: (data) => `₹${data.totalAmount} (${data.paymentMethod.toUpperCase()}) માટે નવો ઓર્ડર #${data.orderId} મળ્યો છે.`,
    },
  },
  order_cancelled_customer: {
    en: {
      title: "Order Cancelled",
      body: (data) => `Your order #${data.orderId} was cancelled.${data.reason ? ` Reason: ${data.reason}` : ""}`,
    },
    hi: {
      title: "ऑर्डर रद्द किया गया",
      body: (data) => `आपका ऑर्डर #${data.orderId} रद्द कर दिया गया है।${data.reason ? ` कारण: ${data.reason}` : ""}`,
    },
    gu: {
      title: "ઓર્ડર રદ કરવામાં આવ્યો",
      body: (data) => `તમારો ઓર્ડર #${data.orderId} રદ કરવામાં આવ્યો છે.${data.reason ? ` કારણ: ${data.reason}` : ""}`,
    },
  },
  order_cancelled_owner: {
    en: {
      title: "Order Cancelled",
      body: (data) => `Order #${data.orderId} has been cancelled.${data.reason ? ` Reason: ${data.reason}` : ""}`,
    },
    hi: {
      title: "ऑर्डर रद्द हुआ",
      body: (data) => `ऑर्डर #${data.orderId} रद्द हो गया है।${data.reason ? ` कारण: ${data.reason}` : ""}`,
    },
    gu: {
      title: "ઓર્ડર રદ થયો",
      body: (data) => `ઓર્ડર #${data.orderId} રદ કરવામાં આવ્યો છે.${data.reason ? ` કારણ: ${data.reason}` : ""}`,
    },
  },
  order_revived_owner: {
    en: {
      title: "Order Revived & Active",
      body: (data) => `Order #${data.orderId} has been revived and restored to active/pending status.`,
    },
    hi: {
      title: "ऑर्डर पुनः सक्रिय किया गया",
      body: (data) => `ऑर्डर #${data.orderId} को पुनः सक्रिय/लंबित स्थिति में बहाल कर दिया गया है।`,
    },
    gu: {
      title: "ઓર્ડર ફરી સક્રિય કર્યો",
      body: (data) => `ઓર્ડર #${data.orderId} ને ફરીથી સક્રિય/પેન્ડિંગ સ્થિતિમાં પુનઃસ્થાપિત કરવામાં આવ્યો છે.`,
    },
  },
  restaurant_approved_owner: {
    en: {
      title: "Restaurant Onboarding Approved!",
      body: (data) => `Great news! "${data.restaurantName}" has been approved by platform administration. You can now publish menus.`,
    },
    hi: {
      title: "रेस्टोरेंट ऑनबोर्डिंग स्वीकृत!",
      body: (data) => `बधाई! "${data.restaurantName}" को प्लेटफॉर्म प्रशासन द्वारा अनुमोदित कर दिया गया है।`,
    },
    gu: {
      title: "રેસ્ટોરન્ટ મંજૂર થયેલ છે!",
      body: (data) => `અભિનંદન! "${data.restaurantName}" ને પ્લેટફોર્મ એડમિનિસ્ટ્રેશન દ્વારા મંજૂર કરવામાં આવ્યું છે.`,
    },
  },
  approval_request_admin: {
    en: {
      title: "New Restaurant Approval Request",
      body: (data) => `New restaurant "${data.restaurantName}" registered by ${data.ownerName} (${data.ownerPhone}). Awaiting approval.`,
    },
    hi: {
      title: "नया रेस्टोरेंट अनुमोदन अनुरोध",
      body: (data) => `${data.ownerName} (${data.ownerPhone}) द्वारा नया रेस्टोरेंट "${data.restaurantName}" पंजीकृत किया गया।`,
    },
    gu: {
      title: "નવી રેસ્ટોરન્ટ મંજૂરી વિનંતી",
      body: (data) => `${data.ownerName} (${data.ownerPhone}) દ્વારા નવી રેસ્ટોરન્ટ "${data.restaurantName}" નોંધાયેલ છે.`,
    },
  },
  new_menu_posted_customer: {
    en: {
      title: "Today's Menu is Live!",
      body: (data) => `${data.restaurantName} posted today's menu: ${data.menuName || "Fresh Home Thali"}. Place your order now!`,
    },
    hi: {
      title: "आज का मेनू उपलब्ध है!",
      body: (data) => `${data.restaurantName} ने आज का मेनू पोस्ट किया: ${data.menuName || "ताज़ा थाली"}। अभी ऑर्डर करें!`,
    },
    gu: {
      title: "આજનું મેનુ લાઈવ છે!",
      body: (data) => `${data.restaurantName} એ આજનું મેનુ પોસ્ટ કર્યું છે: ${data.menuName || "ગરમા ગરમ થાળી"}. હમણાં જ ઓર્ડર કરો!`,
    },
  },
};

class NotificationService {
  /**
   * Helper to resolve localized title and body
   */
  static getLocalizedContent(templateKey, lang, data) {
    const template = NOTIFICATION_TEMPLATES[templateKey];
    if (!template) {
      return {
        title: data.defaultTitle || "Dream Thali Notification",
        message: data.defaultBody || "",
      };
    }
    const resolvedLang = template[lang] ? lang : "en";
    const loc = template[resolvedLang];
    return {
      title: loc.title,
      message: loc.body(data),
    };
  }

  /**
   * Insert notification into DB and track for push dispatch
   */
  static async createNotification(
    clientOrDb,
    { userId, orderId = null, paymentId = null, type, title, message }
  ) {
    const runner = clientOrDb || db;
    const res = await runner.query(
      `INSERT INTO notifications (user_id, order_id, payment_id, notification_type, title, message)
       VALUES ($1, $2, $3, $4, $5, $6)
       RETURNING *`,
      [userId, orderId, paymentId, type, title, message]
    );
    return res.rows[0];
  }

  /**
   * Fetch user's preferred language
   */
  static async getUserLanguage(clientOrDb, userId) {
    const runner = clientOrDb || db;
    const res = await runner.query(
      "SELECT preferred_language FROM users WHERE id = $1",
      [userId]
    );
    return res.rows[0]?.preferred_language || "en";
  }

  /**
   * 1. Order Placed event: Notifies Customer and Restaurant Owner
   */
  static async notifyOrderPlaced(clientOrDb, { order, restaurant, customer }) {
    const customerLang = (customer && customer.preferred_language) || "en";
    const custContent = this.getLocalizedContent("order_placed_customer", customerLang, {
      orderId: order.id,
      restaurantName: restaurant.name,
      totalAmount: parseFloat(order.total_amount).toFixed(2),
    });

    const custNotif = await this.createNotification(clientOrDb, {
      userId: customer ? customer.id : order.customer_id,
      orderId: order.id,
      type: "order_placed",
      title: custContent.title,
      message: custContent.message,
    });

    // Notify Restaurant Owner
    const ownerLang = await this.getUserLanguage(clientOrDb, restaurant.owner_id);
    const ownerContent = this.getLocalizedContent("order_placed_owner", ownerLang, {
      orderId: order.id,
      totalAmount: parseFloat(order.total_amount).toFixed(2),
      paymentMethod: order.payment_method || "COD",
    });

    const ownerNotif = await this.createNotification(clientOrDb, {
      userId: restaurant.owner_id,
      orderId: order.id,
      type: "new_order",
      title: ownerContent.title,
      message: ownerContent.message,
    });

    return { customerNotification: custNotif, ownerNotification: ownerNotif };
  }

  /**
   * 2. Order Cancelled event: Notifies Customer and Restaurant Owner
   */
  static async notifyOrderCancelled(clientOrDb, { order, restaurant, customerId, reason }) {
    const customerLang = await this.getUserLanguage(clientOrDb, customerId);
    const custContent = this.getLocalizedContent("order_cancelled_customer", customerLang, {
      orderId: order.id,
      reason,
    });

    const custNotif = await this.createNotification(clientOrDb, {
      userId: customerId,
      orderId: order.id,
      type: "order_cancelled",
      title: custContent.title,
      message: custContent.message,
    });

    if (restaurant && restaurant.owner_id) {
      const ownerLang = await this.getUserLanguage(clientOrDb, restaurant.owner_id);
      const ownerContent = this.getLocalizedContent("order_cancelled_owner", ownerLang, {
        orderId: order.id,
        reason,
      });

      await this.createNotification(clientOrDb, {
        userId: restaurant.owner_id,
        orderId: order.id,
        type: "order_cancelled",
        title: ownerContent.title,
        message: ownerContent.message,
      });
    }

    return custNotif;
  }

  /**
   * 3. Order Revived event: Notifies Restaurant Owner
   */
  static async notifyOrderRevived(clientOrDb, { order, restaurant }) {
    const ownerLang = await this.getUserLanguage(clientOrDb, restaurant.owner_id);
    const content = this.getLocalizedContent("order_revived_owner", ownerLang, {
      orderId: order.id,
    });

    return await this.createNotification(clientOrDb, {
      userId: restaurant.owner_id,
      orderId: order.id,
      type: "order_revived",
      title: content.title,
      message: content.message,
    });
  }

  /**
   * 4. Restaurant Approved event: Notifies Restaurant Owner
   */
  static async notifyRestaurantApproved(clientOrDb, { restaurant, ownerId }) {
    const targetOwnerId = ownerId || restaurant.owner_id;
    const ownerLang = await this.getUserLanguage(clientOrDb, targetOwnerId);
    const content = this.getLocalizedContent("restaurant_approved_owner", ownerLang, {
      restaurantName: restaurant.name,
    });

    return await this.createNotification(clientOrDb, {
      userId: targetOwnerId,
      type: "restaurant_approved",
      title: content.title,
      message: content.message,
    });
  }

  /**
   * 5. Approval Request Received: Notifies Platform Administrator(s)
   */
  static async notifyApprovalRequestReceived(clientOrDb, { restaurant, owner }) {
    const runner = clientOrDb || db;
    const adminsRes = await runner.query(
      "SELECT id, preferred_language FROM users WHERE role = 'admin'"
    );

    const notifications = [];
    for (const admin of adminsRes.rows) {
      const content = this.getLocalizedContent("approval_request_admin", admin.preferred_language || "en", {
        restaurantName: restaurant.name,
        ownerName: owner.name,
        ownerPhone: owner.phone,
      });

      const notif = await this.createNotification(clientOrDb, {
        userId: admin.id,
        type: "restaurant_approval_request",
        title: content.title,
        message: content.message,
      });
      notifications.push(notif);
    }
    return notifications;
  }

  /**
   * 6. New Menu Posted event: Notifies all Customers linked to that restaurant
   */
  static async notifyNewMenuPosted(clientOrDb, { dailyMenu, restaurant }) {
    const runner = clientOrDb || db;
    const customersRes = await runner.query(
      `SELECT u.id, u.preferred_language 
       FROM users u
       JOIN customer_profiles cp ON cp.user_id = u.id
       WHERE cp.restaurant_id = $1 AND u.role = 'customer'`,
      [restaurant.id]
    );

    const notifications = [];
    for (const customer of customersRes.rows) {
      const content = this.getLocalizedContent(
        "new_menu_posted_customer",
        customer.preferred_language || "en",
        {
          restaurantName: restaurant.name,
          menuName: dailyMenu.title_en || dailyMenu.name_en_snapshot || "Daily Special Thali",
        }
      );

      const notif = await this.createNotification(clientOrDb, {
        userId: customer.id,
        type: "new_menu_posted",
        title: content.title,
        message: content.message,
      });
      notifications.push(notif);
    }
    return notifications;
  }

  /**
   * Register or update Android device push token
   */
  static async registerDeviceToken(clientOrDb, { userId, token, platform = "android" }) {
    const runner = clientOrDb || db;
    const res = await runner.query(
      `INSERT INTO user_device_tokens (user_id, token, platform, updated_at)
       VALUES ($1, $2, $3, NOW())
       ON CONFLICT (user_id, token) 
       DO UPDATE SET platform = EXCLUDED.platform, updated_at = NOW()
       RETURNING *`,
      [userId, token, platform]
    );
    return res.rows[0];
  }

  /**
   * Retrieve notifications for user (with tenant / user isolation)
   */
  static async getUserNotifications(clientOrDb, { userId, unreadOnly = false, limit = 50, offset = 0 }) {
    const runner = clientOrDb || db;
    let query = `
      SELECT id, user_id, order_id, payment_id, notification_type, title, message, is_read, created_at, read_at
      FROM notifications
      WHERE user_id = $1
    `;
    const params = [userId];

    if (unreadOnly) {
      query += ` AND is_read = FALSE`;
    }

    query += ` ORDER BY created_at DESC LIMIT $${params.length + 1} OFFSET $${params.length + 2}`;
    params.push(limit, offset);

    const notifRes = await runner.query(query, params);

    const countRes = await runner.query(
      `SELECT COUNT(*) as total, 
              COUNT(*) FILTER (WHERE is_read = FALSE) as unread
       FROM notifications
       WHERE user_id = $1`,
      [userId]
    );

    return {
      notifications: notifRes.rows,
      total: parseInt(countRes.rows[0].total, 10),
      unread: parseInt(countRes.rows[0].unread, 10),
    };
  }

  /**
   * Mark single notification as read
   */
  static async markAsRead(clientOrDb, { notificationId, userId }) {
    const runner = clientOrDb || db;
    const res = await runner.query(
      `UPDATE notifications 
       SET is_read = TRUE, read_at = NOW()
       WHERE id = $1 AND user_id = $2
       RETURNING *`,
      [notificationId, userId]
    );
    return res.rows[0] || null;
  }

  /**
   * Mark all notifications as read for user
   */
  static async markAllAsRead(clientOrDb, { userId }) {
    const runner = clientOrDb || db;
    const res = await runner.query(
      `UPDATE notifications 
       SET is_read = TRUE, read_at = NOW()
       WHERE user_id = $1 AND is_read = FALSE
       RETURNING id`,
      [userId]
    );
    return { markedCount: res.rowCount };
  }
}

module.exports = NotificationService;
