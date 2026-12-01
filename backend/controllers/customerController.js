const db = require("../config/db");
const translationService = require("../services/translationService");
const NotificationService = require("../services/notificationService");

const getTodayDateString = (tz = "Asia/Kolkata") => {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: tz,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(new Date());
};

const CustomerController = {
  // 1. Restaurant linking
  getLinkedRestaurant: async (req, res) => {
    try {
      const result = await db.query(
        `SELECT cp.restaurant_id, r.id, r.name, r.address, r.contact_phone, r.logo_url, r.photo_url,
                r.approval_status, r.upi_id, r.upi_account_type, r.upi_verification_status
         FROM customer_profiles cp
         LEFT JOIN restaurants r ON r.id = cp.restaurant_id
         WHERE cp.user_id = $1`,
        [req.user.id]
      );

      if (result.rowCount === 0 || !result.rows[0].restaurant_id) {
        return res.json({ success: true, restaurant: null });
      }

      return res.json({ success: true, restaurant: result.rows[0] });
    } catch (error) {
      console.error("Customer getLinkedRestaurant error:", error);
      return res.status(500).json({ success: false, message: "Error fetching linked restaurant" });
    }
  },

  getApprovedRestaurants: async (req, res) => {
    try {
      const result = await db.query(
        `SELECT id, name, address, contact_phone, logo_url, photo_url
         FROM restaurants
         WHERE approval_status = 'approved'
         ORDER BY name ASC`
      );
      return res.json({ success: true, restaurants: result.rows });
    } catch (error) {
      console.error("Customer getApprovedRestaurants error:", error);
      return res.status(500).json({ success: false, message: "Error fetching restaurants" });
    }
  },

  linkRestaurant: async (req, res) => {
    try {
      const { restaurant_id } = req.body;
      if (!restaurant_id) {
        return res.status(400).json({ success: false, message: "Restaurant ID is required" });
      }

      const restRes = await db.query(
        "SELECT id, name FROM restaurants WHERE id = $1 AND approval_status = 'approved'",
        [restaurant_id]
      );

      if (restRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Restaurant not found or not approved" });
      }

      await db.query(
        `INSERT INTO customer_profiles (user_id, restaurant_id)
         VALUES ($1, $2)
         ON CONFLICT (user_id) DO UPDATE SET restaurant_id = $2, updated_at = NOW()`,
        [req.user.id, restaurant_id]
      );

      return res.json({
        success: true,
        message: `Successfully linked to ${restRes.rows[0].name}`,
        restaurant_id,
      });
    } catch (error) {
      console.error("Customer linkRestaurant error:", error);
      return res.status(500).json({ success: false, message: "Error linking restaurant" });
    }
  },

  // 2. Saved Addresses
  getAddresses: async (req, res) => {
    try {
      const result = await db.query(
        "SELECT * FROM customer_addresses WHERE customer_id = $1 ORDER BY is_default DESC, id DESC",
        [req.user.id]
      );
      return res.json({ success: true, addresses: result.rows });
    } catch (error) {
      console.error("Customer getAddresses error:", error);
      return res.status(500).json({ success: false, message: "Error fetching addresses" });
    }
  },

  addAddress: async (req, res) => {
    const client = await db.getClient();
    try {
      const { label, recipient_name, phone, address_line, landmark, latitude, longitude, is_default } = req.body;

      if (!recipient_name || !phone || !address_line) {
        return res.status(400).json({
          success: false,
          message: "Recipient name, phone number, and address line are required",
        });
      }

      await client.query("BEGIN");

      // If this address is set to default, reset other addresses
      if (is_default) {
        await client.query(
          "UPDATE customer_addresses SET is_default = FALSE WHERE customer_id = $1",
          [req.user.id]
        );
      }

      // Check if user has any existing addresses
      const countRes = await client.query(
        "SELECT COUNT(*) FROM customer_addresses WHERE customer_id = $1",
        [req.user.id]
      );
      const shouldBeDefault = is_default || parseInt(countRes.rows[0].count, 10) === 0;

      const result = await client.query(
        `INSERT INTO customer_addresses 
          (customer_id, label, recipient_name, phone, address_line, landmark, latitude, longitude, is_default)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING *`,
        [
          req.user.id,
          label || "Home",
          recipient_name.trim(),
          phone.trim(),
          address_line.trim(),
          landmark ? landmark.trim() : null,
          latitude || null,
          longitude || null,
          shouldBeDefault,
        ]
      );

      await client.query("COMMIT");
      return res.status(201).json({ success: true, address: result.rows[0] });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Customer addAddress error:", error);
      return res.status(500).json({ success: false, message: "Error adding address" });
    } finally {
      client.release();
    }
  },

  updateAddress: async (req, res) => {
    const client = await db.getClient();
    try {
      const addressId = parseInt(req.params.id, 10);
      if (isNaN(addressId)) {
        return res.status(400).json({ success: false, message: "Invalid address ID" });
      }

      const { label, recipient_name, phone, address_line, landmark, latitude, longitude, is_default } = req.body;

      if (!recipient_name || !phone || !address_line) {
        return res.status(400).json({
          success: false,
          message: "Recipient name, phone number, and address line are required",
        });
      }

      await client.query("BEGIN");

      // Verify ownership
      const existingRes = await client.query(
        "SELECT * FROM customer_addresses WHERE id = $1 AND customer_id = $2",
        [addressId, req.user.id]
      );

      if (existingRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Address not found or unauthorized" });
      }

      if (is_default) {
        await client.query(
          "UPDATE customer_addresses SET is_default = FALSE WHERE customer_id = $1",
          [req.user.id]
        );
      }

      const updateRes = await client.query(
        `UPDATE customer_addresses
         SET label = COALESCE($1, label),
             recipient_name = $2,
             phone = $3,
             address_line = $4,
             landmark = $5,
             latitude = COALESCE($6, latitude),
             longitude = COALESCE($7, longitude),
             is_default = COALESCE($8, is_default)
         WHERE id = $9 AND customer_id = $10
         RETURNING *`,
        [
          label ? label.trim() : null,
          recipient_name.trim(),
          phone.trim(),
          address_line.trim(),
          landmark ? landmark.trim() : null,
          latitude !== undefined ? latitude : null,
          longitude !== undefined ? longitude : null,
          is_default !== undefined ? is_default : null,
          addressId,
          req.user.id,
        ]
      );

      await client.query("COMMIT");
      return res.json({ success: true, address: updateRes.rows[0] });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Customer updateAddress error:", error);
      return res.status(500).json({ success: false, message: "Error updating address" });
    } finally {
      client.release();
    }
  },

  deleteAddress: async (req, res) => {
    const client = await db.getClient();
    try {
      const addressId = parseInt(req.params.id, 10);
      if (isNaN(addressId)) {
        return res.status(400).json({ success: false, message: "Invalid address ID" });
      }

      await client.query("BEGIN");

      // Verify ownership
      const existingRes = await client.query(
        "SELECT * FROM customer_addresses WHERE id = $1 AND customer_id = $2",
        [addressId, req.user.id]
      );

      if (existingRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Address not found or unauthorized" });
      }

      const wasDefault = existingRes.rows[0].is_default;

      await client.query(
        "DELETE FROM customer_addresses WHERE id = $1 AND customer_id = $2",
        [addressId, req.user.id]
      );

      // If deleted address was default, promote the newest remaining address to default
      if (wasDefault) {
        const remainingRes = await client.query(
          "SELECT id FROM customer_addresses WHERE customer_id = $1 ORDER BY id DESC LIMIT 1",
          [req.user.id]
        );
        if (remainingRes.rowCount > 0) {
          await client.query(
            "UPDATE customer_addresses SET is_default = TRUE WHERE id = $1",
            [remainingRes.rows[0].id]
          );
        }
      }

      await client.query("COMMIT");
      return res.json({ success: true, message: "Address deleted successfully" });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Customer deleteAddress error:", error);
      return res.status(500).json({ success: false, message: "Error deleting address" });
    } finally {
      client.release();
    }
  },

  // 3. Today's Menu
  getTodayMenu: async (req, res) => {
    try {
      // Find customer's linked restaurant
      const cpRes = await db.query(
        "SELECT restaurant_id FROM customer_profiles WHERE user_id = $1",
        [req.user.id]
      );

      if (cpRes.rowCount === 0 || !cpRes.rows[0].restaurant_id) {
        return res.status(400).json({
          success: false,
          message: "Please choose your linked tiffin service first",
          not_linked: true,
        });
      }

      const restaurantId = cpRes.rows[0].restaurant_id;
      const targetDate = req.query.date || getTodayDateString();
      const lang = req.query.lang || req.headers["accept-language"] || req.user.preferred_language || "en";

      // Fetch restaurant info
      const restRes = await db.query(
        "SELECT id, name, address, contact_phone, logo_url, photo_url, upi_id, approval_status FROM restaurants WHERE id = $1",
        [restaurantId]
      );
      const restaurant = restRes.rows[0];

      if (restaurant.approval_status !== "approved") {
        return res.json({
          success: true,
          restaurant,
          menu: null,
          message: "This restaurant is temporarily unavailable (pending administrator approval).",
        });
      }

      // Check all published menus for today (matching targetDate or PostgreSQL local date)
      const menusRes = await db.query(
        `SELECT * FROM daily_menus 
         WHERE restaurant_id = $1 AND (menu_date = $2 OR menu_date = (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Kolkata')::DATE OR menu_date = CURRENT_DATE) AND status = 'published'
         ORDER BY id ASC`,
        [restaurantId, targetDate]
      );

      if (menusRes.rowCount === 0) {
        return res.json({
          success: true,
          restaurant,
          menu: null,
          menus: [],
          message: "Today's menu has not been published yet. Please check back shortly!",
        });
      }

      const allItems = [];
      const publishedMenusWithItems = [];

      for (const menu of menusRes.rows) {
        // Fetch thali items for this menu
        const itemsRes = await db.query(
          `SELECT dmi.*,
                  ct.translated_name as dmi_translated_name
           FROM daily_menu_items dmi
           LEFT JOIN content_translations ct ON ct.content_id = dmi.id AND ct.content_type = 'daily_menu_item' AND ct.language_code = $2
           WHERE dmi.daily_menu_id = $1 AND dmi.is_available = TRUE 
           ORDER BY dmi.display_order ASC`,
          [menu.id, lang]
        );

        const items = [];
        for (const item of itemsRes.rows) {
          const compsRes = await db.query(
            `SELECT dmc.*, fi.name_en as food_name, fi.photo_url as food_photo_url,
                    ct_fi.translated_name as fi_translated_name,
                    ct_dmc.translated_name as dmc_translated_name
             FROM daily_menu_item_components dmc
             LEFT JOIN food_items fi ON fi.id = dmc.food_item_id
             LEFT JOIN content_translations ct_fi ON ct_fi.content_id = fi.id AND ct_fi.content_type = 'food_item' AND ct_fi.language_code = $2
             LEFT JOIN content_translations ct_dmc ON ct_dmc.content_id = dmc.id AND ct_dmc.content_type = 'daily_menu_item_component' AND ct_dmc.language_code = $2
             WHERE dmc.daily_menu_item_id = $1 AND dmc.is_muted = FALSE
             ORDER BY dmc.display_order ASC, dmc.slot_number ASC`,
            [item.id, lang]
          );

          // Fetch modification rules
          const rulesRes = await db.query(
            `SELECT * FROM daily_menu_modification_rules 
             WHERE daily_menu_item_id = $1 AND is_allowed = TRUE`,
            [item.id]
          );

          const rulesMap = {};
          rulesRes.rows.forEach((r) => {
            if (!rulesMap[r.component_id]) rulesMap[r.component_id] = [];
            rulesMap[r.component_id].push(r);
          });

          const components = compsRes.rows.map((c) => {
            const compTrans = c.dmc_translated_name || c.fi_translated_name || (lang !== "en" ? translationService.translateText(c.component_name_snapshot || c.food_name, lang) : null);
            return {
              ...c,
              display_name: lang !== "en" && compTrans ? compTrans : (c.component_name_snapshot || c.food_name),
              photo_url: c.food_photo_url || null,
              modification_rules: rulesMap[c.id] || [],
            };
          });

          const itemTrans = item.dmi_translated_name || (lang !== "en" ? translationService.translateText(item.name_en_snapshot, lang) : null);
          const itemObj = {
            ...item,
            display_name: lang !== "en" && itemTrans ? itemTrans : (item.name_en_snapshot || "Daily Thali"),
            components,
          };
          items.push(itemObj);
          allItems.push(itemObj);
        }

        publishedMenusWithItems.push({
          ...menu,
          items,
        });
      }

      // Fetch available catalogue add-ons for the restaurant (only visible items in visible categories)
      const addonsRes = await db.query(
        `SELECT fi.*, fc.name_en as category_name, ac.name as addon_category_name,
                ct.translated_name, ct.translated_description
         FROM food_items fi
         LEFT JOIN food_categories fc ON fc.id = fi.category_id
         LEFT JOIN addon_categories ac ON ac.id = fi.addon_category_id
         LEFT JOIN content_translations ct ON ct.content_id = fi.id AND ct.content_type = 'food_item' AND ct.language_code = $2
         WHERE fi.restaurant_id = $1 AND fi.is_active = TRUE AND fi.is_visible = TRUE AND fi.is_available = TRUE
           AND (fi.addon_category_id IS NULL OR ac.is_visible = TRUE)
         ORDER BY fi.id ASC`,
        [restaurantId, lang]
      );

      const addons = addonsRes.rows.map((a) => {
        const transName = a.translated_name || (lang !== "en" ? translationService.translateText(a.name_en, lang) : null);
        const transDesc = a.translated_description || (lang !== "en" ? translationService.translateText(a.description_en, lang) : null);
        return {
          ...a,
          display_name: lang !== "en" && transName ? transName : a.name_en,
          display_description: lang !== "en" && transDesc ? transDesc : a.description_en,
          photo_url: a.photo_url || null,
        };
      });

      return res.json({
        success: true,
        restaurant,
        menus: publishedMenusWithItems,
        menu: {
          id: publishedMenusWithItems[0]?.id,
          menu_date: publishedMenusWithItems[0]?.menu_date,
          items: allItems,
          addons,
        },
      });
    } catch (error) {
      console.error("Customer getTodayMenu error:", error);
      return res.status(500).json({ success: false, message: "Error fetching today's menu" });
    }
  },

  // 4. Place Order
  placeOrder: async (req, res) => {
    const client = await db.getClient();
    try {
      const {
        items, // array of { daily_menu_item_id, quantity, adjustments: [{ component_id, type, amount, description }] }
        addons, // array of { food_item_id, quantity }
        delivery_address, // object: { recipient_name, phone, address_line, landmark, latitude, longitude }
        delivery_instructions,
        payment_method, // 'cash' or 'upi'
        transaction_ref, // optional UPI transaction reference / UTR
        order_lat,       // optional: order-time GPS latitude
        order_lng,       // optional: order-time GPS longitude
        location_source, // optional: 'device_gps' or 'saved_address'
      } = req.body;

      if (!payment_method || !["cash", "upi"].includes(payment_method)) {
        return res.status(400).json({ success: false, message: "Valid payment method ('cash' or 'upi') is required" });
      }

      if (!delivery_address || !delivery_address.address_line || !delivery_address.recipient_name) {
        return res.status(400).json({ success: false, message: "Complete delivery address is required" });
      }

      if ((!items || items.length === 0) && (!addons || addons.length === 0)) {
        return res.status(400).json({ success: false, message: "Your order must contain at least one item" });
      }

      // Check linked restaurant
      const cpRes = await client.query(
        "SELECT restaurant_id FROM customer_profiles WHERE user_id = $1",
        [req.user.id]
      );

      if (cpRes.rowCount === 0 || !cpRes.rows[0].restaurant_id) {
        return res.status(400).json({ success: false, message: "No restaurant linked to customer account" });
      }

      const restaurantId = cpRes.rows[0].restaurant_id;

      // Check restaurant approval
      const restRes = await client.query(
        "SELECT * FROM restaurants WHERE id = $1 AND approval_status = 'approved'",
        [restaurantId]
      );

      if (restRes.rowCount === 0) {
        return res.status(400).json({ success: false, message: "Restaurant is not approved or currently inactive" });
      }
      const restaurant = restRes.rows[0];

      if (payment_method === "upi" && !restaurant.upi_id) {
        return res.status(400).json({
          success: false,
          message: "Online UPI payment is not configured for this restaurant. Please choose Cash on Delivery.",
        });
      }

      await client.query("BEGIN");

      // Verify today's published menu exists for the restaurant (at least one)
      const todayStr = getTodayDateString();
      const anyMenuRes = await client.query(
        "SELECT id FROM daily_menus WHERE restaurant_id = $1 AND (menu_date = $2 OR menu_date = (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Kolkata')::DATE OR menu_date = CURRENT_DATE) AND status = 'published' LIMIT 1",
        [restaurantId, todayStr]
      );

      if (anyMenuRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: "Today's menu is no longer available for ordering",
        });
      }

      // Authoritative pricing calculations
      let calculatedSubtotal = 0;
      const orderItemsToInsert = [];

      // Process Thali items
      if (Array.isArray(items)) {
        for (const itm of items) {
          const qty = parseInt(itm.quantity, 10);
          if (isNaN(qty) || qty <= 0) continue;

          // Fetch daily menu item - validate it belongs to a published menu for today for this restaurant
          const dmiRes = await client.query(
            `SELECT dmi.* FROM daily_menu_items dmi
             JOIN daily_menus dm ON dm.id = dmi.daily_menu_id
             WHERE dmi.id = $1 AND dm.restaurant_id = $2
             AND (dm.menu_date = $3 OR dm.menu_date = (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Kolkata')::DATE OR dm.menu_date = CURRENT_DATE)
             AND dm.status = 'published' AND dmi.is_available = TRUE`,
            [itm.daily_menu_item_id, restaurantId, todayStr]
          );

          if (dmiRes.rowCount === 0) {
            await client.query("ROLLBACK");
            return res.status(400).json({
              success: false,
              message: `Thali item #${itm.daily_menu_item_id} is unavailable`,
            });
          }

          const dmi = dmiRes.rows[0];
          let itemUnitPrice = parseFloat(dmi.price);
          let adjustmentsTotal = 0;
          const validAdjustments = [];

          // Process adjustments if any
          if (Array.isArray(itm.adjustments)) {
            for (const adj of itm.adjustments) {
              const ruleRes = await client.query(
                `SELECT * FROM daily_menu_modification_rules 
                 WHERE daily_menu_item_id = $1 AND component_id = $2 AND modification_type = $3 AND is_allowed = TRUE`,
                [dmi.id, adj.component_id, adj.type]
              );

              if (ruleRes.rowCount > 0) {
                const rule = ruleRes.rows[0];
                const adjAmount = parseFloat(rule.price_adjustment);
                adjustmentsTotal += adjAmount;
                validAdjustments.push({
                  adjustment_type: adjAmount < 0 ? "discount" : "extra_charge",
                  description_snapshot: `${rule.modification_type} adjustment`,
                  amount: Math.abs(adjAmount),
                });
              }
            }
          }

          const effectiveUnitPrice = Math.max(0, itemUnitPrice + adjustmentsTotal);
          const lineSubtotal = effectiveUnitPrice * qty;
          calculatedSubtotal += lineSubtotal;

          orderItemsToInsert.push({
            item_type: "thali",
            daily_menu_item_id: dmi.id,
            food_item_id: null,
            item_name_snapshot: dmi.name_en_snapshot,
            quantity: qty,
            unit_price: effectiveUnitPrice,
            subtotal: lineSubtotal,
            adjustments: validAdjustments,
          });
        }
      }

      // Process Addon items
      if (Array.isArray(addons)) {
        for (const ad of addons) {
          const qty = parseInt(ad.quantity, 10);
          if (isNaN(qty) || qty <= 0) continue;

          const fiRes = await client.query(
            "SELECT * FROM food_items WHERE id = $1 AND restaurant_id = $2 AND is_available = TRUE AND is_active = TRUE AND is_visible = TRUE",
            [ad.food_item_id, restaurantId]
          );

          if (fiRes.rowCount === 0) {
            await client.query("ROLLBACK");
            return res.status(400).json({
              success: false,
              message: `Addon item #${ad.food_item_id} is unavailable`,
            });
          }

          const fi = fiRes.rows[0];
          const unitPrice = parseFloat(fi.price);
          const lineSubtotal = unitPrice * qty;
          calculatedSubtotal += lineSubtotal;
          const fiPieces = parseInt(fi.pieces, 10) > 0 ? parseInt(fi.pieces, 10) : 1;
          const nameSnapshot = fiPieces > 1 ? `${fi.name_en} (${fiPieces} pcs)` : fi.name_en;

          orderItemsToInsert.push({
            item_type: "extra_item",
            daily_menu_item_id: null,
            food_item_id: fi.id,
            item_name_snapshot: nameSnapshot,
            quantity: qty,
            unit_price: unitPrice,
            subtotal: lineSubtotal,
            adjustments: [],
          });
        }
      }

      if (orderItemsToInsert.length === 0) {
        await client.query("ROLLBACK");
        return res.status(400).json({ success: false, message: "No valid items selected for order" });
      }

      const deliveryCharge = 0.00;
      const discountAmount = 0.00;
      const totalAmount = calculatedSubtotal + deliveryCharge - discountAmount;

      // 1. Create order — validate and store GPS if provided
      const validLat = (typeof order_lat === 'number' && order_lat >= -90 && order_lat <= 90) ? order_lat : null;
      const validLng = (typeof order_lng === 'number' && order_lng >= -180 && order_lng <= 180) ? order_lng : null;
      const hasGps = validLat !== null && validLng !== null;
      const orderRes = await client.query(
        `INSERT INTO orders 
          (customer_id, restaurant_id, order_status, delivery_address_snapshot, delivery_instructions, subtotal, discount_amount, delivery_charge, total_amount, customer_lat, customer_lng, location_source)
         VALUES ($1, $2, 'pending', $3, $4, $5, $6, $7, $8, $9, $10, $11)
         RETURNING *`,
        [
          req.user.id,
          restaurantId,
          JSON.stringify(delivery_address),
          delivery_instructions ? delivery_instructions.trim() : null,
          calculatedSubtotal,
          discountAmount,
          deliveryCharge,
          totalAmount,
          hasGps ? validLat : null,
          hasGps ? validLng : null,
          hasGps ? (location_source || 'device_gps') : (delivery_address?.latitude ? 'saved_address' : null),
        ]
      );
      const order = orderRes.rows[0];

      // 2. Insert order items
      for (const item of orderItemsToInsert) {
        const oiRes = await client.query(
          `INSERT INTO order_items 
            (order_id, item_type, daily_menu_item_id, food_item_id, item_name_snapshot, quantity, unit_price, subtotal)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING id`,
          [
            order.id,
            item.item_type,
            item.daily_menu_item_id,
            item.food_item_id,
            item.item_name_snapshot,
            item.quantity,
            item.unit_price,
            item.subtotal,
          ]
        );
        const orderItemId = oiRes.rows[0].id;

        // Insert adjustments if any
        for (const adj of item.adjustments) {
          await client.query(
            `INSERT INTO order_item_price_adjustments (order_item_id, adjustment_type, description_snapshot, amount)
             VALUES ($1, $2, $3, $4)`,
            [orderItemId, adj.adjustment_type, adj.description_snapshot, adj.amount]
          );
        }
      }

      // 3. Create payment record
      let paymentRecord = null;
      if (payment_method === "cash") {
        const pRes = await client.query(
          `INSERT INTO payments 
            (order_id, payment_method, payment_status, verification_status, amount)
           VALUES ($1, 'cash', 'pending', 'not_required', $2) RETURNING *`,
          [order.id, totalAmount]
        );
        paymentRecord = pRes.rows[0];
      } else {
        const pRes = await client.query(
          `INSERT INTO payments 
            (order_id, payment_method, payment_status, verification_status, amount, provider_name, provider_transaction_id)
           VALUES ($1, 'upi', 'pending', 'pending', $2, 'Direct UPI', $3) RETURNING *`,
          [order.id, totalAmount, transaction_ref ? transaction_ref.trim() : null]
        );
        paymentRecord = pRes.rows[0];
      }

      // 4. Create notifications for customer and restaurant owner
      try {
        await NotificationService.notifyOrderPlaced(client, {
          order: { ...order, payment_method },
          restaurant,
          customer: req.user,
        });
      } catch (notifErr) {
        console.error("Error creating order placed notifications:", notifErr);
      }

      await client.query("COMMIT");

      // Generate UPI Intent / URI if payment is UPI
      let upiUri = null;
      if (payment_method === "upi" && restaurant.upi_id) {
        const encName = encodeURIComponent(restaurant.name);
        const encNote = encodeURIComponent(`Order #${order.id} Dream Thali`);
        upiUri = `upi://pay?pa=${restaurant.upi_id}&pn=${encName}&am=${totalAmount.toFixed(2)}&cu=INR&tn=${encNote}`;
      }

      return res.status(201).json({
        success: true,
        message: "Order placed successfully!",
        order,
        payment: paymentRecord,
        upi_uri: upiUri,
        restaurant_phone: restaurant.contact_phone,
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Customer placeOrder error:", error);
      return res.status(500).json({ success: false, message: "Error processing order" });
    } finally {
      client.release();
    }
  },

  // 5. Customer Orders List & Details
  getOrders: async (req, res) => {
    try {
      const ordersRes = await db.query(
        `SELECT o.*, r.name as restaurant_name, r.contact_phone as restaurant_phone,
                p.payment_method, p.payment_status, p.verification_status, p.refund_status
         FROM orders o
         JOIN restaurants r ON r.id = o.restaurant_id
         LEFT JOIN payments p ON p.order_id = o.id
         WHERE o.customer_id = $1
         ORDER BY o.created_at DESC`,
        [req.user.id]
      );

      const orderIds = ordersRes.rows.map((o) => o.id);
      let itemsMap = {};

      if (orderIds.length > 0) {
        const itemsRes = await db.query(
          `SELECT oi.* 
           FROM order_items oi
           WHERE oi.order_id = ANY($1)`,
          [orderIds]
        );

        itemsRes.rows.forEach((itm) => {
          if (!itemsMap[itm.order_id]) itemsMap[itm.order_id] = [];
          itemsMap[itm.order_id].push(itm);
        });
      }

      const orders = ordersRes.rows.map((o) => ({
        ...o,
        items: itemsMap[o.id] || [],
      }));

      return res.json({ success: true, orders });
    } catch (error) {
      console.error("Customer getOrders error:", error);
      return res.status(500).json({ success: false, message: "Error fetching past orders" });
    }
  },

  getOrderById: async (req, res) => {
    try {
      const { id } = req.params;
      const orderRes = await db.query(
        `SELECT o.*, r.name as restaurant_name, r.contact_phone as restaurant_phone, r.upi_id,
                p.payment_method, p.payment_status, p.verification_status, p.refund_status
         FROM orders o
         JOIN restaurants r ON r.id = o.restaurant_id
         LEFT JOIN payments p ON p.order_id = o.id
         WHERE o.id = $1 AND o.customer_id = $2`,
        [id, req.user.id]
      );

      if (orderRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Order not found" });
      }

      const order = orderRes.rows[0];
      const itemsRes = await db.query(
        "SELECT * FROM order_items WHERE order_id = $1",
        [order.id]
      );

      return res.json({
        success: true,
        order: {
          ...order,
          items: itemsRes.rows,
        },
      });
    } catch (error) {
      console.error("Customer getOrderById error:", error);
      return res.status(500).json({ success: false, message: "Error fetching order details" });
    }
  },

  confirmUpiPayment: async (req, res) => {
    try {
      const orderId = parseInt(req.params.id, 10);
      const { transaction_ref } = req.body;

      const orderRes = await db.query(
        "SELECT * FROM orders WHERE id = $1 AND customer_id = $2",
        [orderId, req.user.id]
      );

      if (orderRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Order not found" });
      }

      await db.query(
        `UPDATE payments
         SET transaction_reference = COALESCE($1, transaction_reference),
             updated_at = NOW()
         WHERE order_id = $2 AND payment_method = 'upi'`,
        [transaction_ref ? transaction_ref.trim() : null, orderId]
      );

      return res.json({
        success: true,
        message: "Payment reference submitted successfully",
      });
    } catch (error) {
      console.error("Customer confirmUpiPayment error:", error);
      return res.status(500).json({ success: false, message: "Error updating payment" });
    }
  },
};

module.exports = CustomerController;
