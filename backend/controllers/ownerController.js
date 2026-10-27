const db = require("../config/db");

const OwnerController = {
  // 1. Restaurant Profile
  getRestaurant: async (req, res) => {
    try {
      return res.json({ success: true, restaurant: req.restaurant });
    } catch (error) {
      console.error("Owner getRestaurant error:", error);
      return res.status(500).json({ success: false, message: "Error fetching restaurant details" });
    }
  },

  updateRestaurant: async (req, res) => {
    try {
      const { name, address, contact_phone, upi_id, upi_account_type } = req.body;
      const restaurantId = req.restaurant.id;

      const updates = [];
      const values = [];
      let idx = 1;

      if (name) {
        updates.push(`name = $${idx++}`);
        values.push(name.trim());
      }
      if (address !== undefined) {
        updates.push(`address = $${idx++}`);
        values.push(address ? address.trim() : null);
      }
      if (contact_phone) {
        updates.push(`contact_phone = $${idx++}`);
        values.push(contact_phone.trim());
      }
      if (upi_id !== undefined) {
        updates.push(`upi_id = $${idx++}`);
        values.push(upi_id ? upi_id.trim() : null);

        // If upi_id changed, reset verification status to pending unless null
        if (upi_id) {
          updates.push(`upi_verification_status = 'pending'`);
          updates.push(`upi_verified_at = NULL`);
        } else {
          updates.push(`upi_verification_status = 'pending'`);
          updates.push(`upi_verified_at = NULL`);
        }
      }
      if (upi_account_type !== undefined) {
        updates.push(`upi_account_type = $${idx++}`);
        values.push(upi_account_type || null);
      }

      if (updates.length === 0) {
        return res.json({ success: true, restaurant: req.restaurant });
      }

      updates.push(`updated_at = NOW()`);
      values.push(restaurantId);

      const q = `UPDATE restaurants SET ${updates.join(", ")} WHERE id = $${idx} RETURNING *`;
      const result = await db.query(q, values);

      return res.json({
        success: true,
        message: "Restaurant details updated successfully",
        restaurant: result.rows[0],
      });
    } catch (error) {
      console.error("Owner updateRestaurant error:", error);
      return res.status(500).json({ success: false, message: "Error updating restaurant details" });
    }
  },

  // 2. Categories
  getCategories: async (req, res) => {
    try {
      const result = await db.query(
        "SELECT * FROM food_categories WHERE restaurant_id = $1 ORDER BY name_en ASC",
        [req.restaurant.id]
      );
      return res.json({ success: true, categories: result.rows });
    } catch (error) {
      console.error("Owner getCategories error:", error);
      return res.status(500).json({ success: false, message: "Error fetching categories" });
    }
  },

  createCategory: async (req, res) => {
    try {
      const { name_en } = req.body;
      if (!name_en) {
        return res.status(400).json({ success: false, message: "Category name is required" });
      }

      const result = await db.query(
        `INSERT INTO food_categories (restaurant_id, name_en) 
         VALUES ($1, $2) 
         ON CONFLICT (restaurant_id, name_en) DO UPDATE SET is_active = TRUE, updated_at = NOW()
         RETURNING *`,
        [req.restaurant.id, name_en.trim()]
      );

      return res.status(201).json({ success: true, category: result.rows[0] });
    } catch (error) {
      console.error("Owner createCategory error:", error);
      return res.status(500).json({ success: false, message: "Error creating category" });
    }
  },

  // 3. Catalogue / Food items
  getCatalogue: async (req, res) => {
    try {
      const itemsRes = await db.query(
        `SELECT fi.*, fc.name_en as category_name
         FROM food_items fi
         LEFT JOIN food_categories fc ON fc.id = fi.category_id
         WHERE fi.restaurant_id = $1 AND fi.is_active = TRUE
         ORDER BY fi.id DESC`,
        [req.restaurant.id]
      );

      const itemIds = itemsRes.rows.map((i) => i.id);
      let translationsMap = {};

      if (itemIds.length > 0) {
        const transRes = await db.query(
          `SELECT * FROM content_translations 
           WHERE content_type = 'food_item' AND content_id = ANY($1)`,
          [itemIds]
        );
        transRes.rows.forEach((t) => {
          if (!translationsMap[t.content_id]) translationsMap[t.content_id] = {};
          translationsMap[t.content_id][t.language_code] = t;
        });
      }

      const items = itemsRes.rows.map((item) => ({
        ...item,
        translations: translationsMap[item.id] || {},
      }));

      return res.json({ success: true, items });
    } catch (error) {
      console.error("Owner getCatalogue error:", error);
      return res.status(500).json({ success: false, message: "Error fetching catalogue" });
    }
  },

  createFoodItem: async (req, res) => {
    const client = await db.getClient();
    try {
      const { name_en, description_en, category_id, price, is_visible, is_available, translations } = req.body;

      if (!name_en) {
        return res.status(400).json({ success: false, message: "Item name in English is required" });
      }

      await client.query("BEGIN");

      const itemRes = await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, name_en, description_en, price, is_visible, is_available)
         VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING *`,
        [
          req.restaurant.id,
          category_id || null,
          name_en.trim(),
          description_en ? description_en.trim() : null,
          parseFloat(price) || 0,
          is_visible !== false,
          is_available !== false,
        ]
      );
      const item = itemRes.rows[0];

      // Save translations if provided
      if (translations && typeof translations === "object") {
        for (const [lang, trans] of Object.entries(translations)) {
          if (["hi", "gu"].includes(lang) && (trans.name || trans.description)) {
            await client.query(
              `INSERT INTO content_translations 
                (content_type, content_id, language_code, translated_name, translated_description, translation_source, is_reviewed)
               VALUES ('food_item', $1, $2, $3, $4, 'manual', TRUE)
               ON CONFLICT (content_type, content_id, language_code)
               DO UPDATE SET translated_name = $3, translated_description = $4, is_reviewed = TRUE, updated_at = NOW()`,
              [item.id, lang, trans.name ? trans.name.trim() : null, trans.description ? trans.description.trim() : null]
            );
          }
        }
      }

      await client.query("COMMIT");
      return res.status(201).json({ success: true, item });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner createFoodItem error:", error);
      return res.status(500).json({ success: false, message: "Error creating catalogue item" });
    } finally {
      client.release();
    }
  },

  updateFoodItem: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;
      const { name_en, description_en, category_id, price, is_visible, is_available, translations } = req.body;

      await client.query("BEGIN");

      const updates = [];
      const values = [];
      let idx = 1;

      if (name_en) {
        updates.push(`name_en = $${idx++}`);
        values.push(name_en.trim());
      }
      if (description_en !== undefined) {
        updates.push(`description_en = $${idx++}`);
        values.push(description_en ? description_en.trim() : null);
      }
      if (category_id !== undefined) {
        updates.push(`category_id = $${idx++}`);
        values.push(category_id || null);
      }
      if (price !== undefined) {
        updates.push(`price = $${idx++}`);
        values.push(parseFloat(price) || 0);
      }
      if (is_visible !== undefined) {
        updates.push(`is_visible = $${idx++}`);
        values.push(!!is_visible);
      }
      if (is_available !== undefined) {
        updates.push(`is_available = $${idx++}`);
        values.push(!!is_available);
      }

      updates.push(`updated_at = NOW()`);
      values.push(id);
      values.push(req.restaurant.id);

      const q = `UPDATE food_items SET ${updates.join(", ")} WHERE id = $${idx++} AND restaurant_id = $${idx} RETURNING *`;
      const itemRes = await client.query(q, values);

      if (itemRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Item not found" });
      }

      // Update translations
      if (translations && typeof translations === "object") {
        for (const [lang, trans] of Object.entries(translations)) {
          if (["hi", "gu"].includes(lang)) {
            await client.query(
              `INSERT INTO content_translations 
                (content_type, content_id, language_code, translated_name, translated_description, translation_source, is_reviewed)
               VALUES ('food_item', $1, $2, $3, $4, 'manual', TRUE)
               ON CONFLICT (content_type, content_id, language_code)
               DO UPDATE SET translated_name = $3, translated_description = $4, is_reviewed = TRUE, updated_at = NOW()`,
              [id, lang, trans.name ? trans.name.trim() : null, trans.description ? trans.description.trim() : null]
            );
          }
        }
      }

      await client.query("COMMIT");
      return res.json({ success: true, item: itemRes.rows[0] });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner updateFoodItem error:", error);
      return res.status(500).json({ success: false, message: "Error updating catalogue item" });
    } finally {
      client.release();
    }
  },

  // 4. Thali Templates
  getTemplates: async (req, res) => {
    try {
      const templatesRes = await db.query(
        "SELECT * FROM thali_templates WHERE restaurant_id = $1 AND is_active = TRUE ORDER BY id ASC",
        [req.restaurant.id]
      );

      const templates = [];
      for (const t of templatesRes.rows) {
        const compsRes = await db.query(
          `SELECT tc.*, fc.name_en as category_name
           FROM thali_template_components tc
           LEFT JOIN food_categories fc ON fc.id = tc.category_id
           WHERE tc.thali_template_id = $1
           ORDER BY tc.display_order ASC, tc.slot_number ASC`,
          [t.id]
        );

        // Fetch modification rules
        const compIds = compsRes.rows.map((c) => c.id);
        let rulesMap = {};
        if (compIds.length > 0) {
          const rulesRes = await db.query(
            "SELECT * FROM thali_modification_rules WHERE component_id = ANY($1)",
            [compIds]
          );
          rulesRes.rows.forEach((r) => {
            if (!rulesMap[r.component_id]) rulesMap[r.component_id] = [];
            rulesMap[r.component_id].push(r);
          });
        }

        const components = compsRes.rows.map((c) => ({
          ...c,
          modification_rules: rulesMap[c.id] || [],
        }));

        templates.push({
          ...t,
          components,
        });
      }

      return res.json({ success: true, templates });
    } catch (error) {
      console.error("Owner getTemplates error:", error);
      return res.status(500).json({ success: false, message: "Error fetching templates" });
    }
  },

  createTemplate: async (req, res) => {
    const client = await db.getClient();
    try {
      const { name_en, standard_price, components } = req.body;

      if (!name_en || standard_price === undefined) {
        return res.status(400).json({ success: false, message: "Template name and price are required" });
      }

      await client.query("BEGIN");

      const tRes = await client.query(
        `INSERT INTO thali_templates (restaurant_id, name_en, standard_price)
         VALUES ($1, $2, $3) RETURNING *`,
        [req.restaurant.id, name_en.trim(), parseFloat(standard_price)]
      );
      const template = tRes.rows[0];

      if (Array.isArray(components)) {
        for (let i = 0; i < components.length; i++) {
          const c = components[i];
          const cRes = await client.query(
            `INSERT INTO thali_template_components 
              (thali_template_id, category_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING id`,
            [
              template.id,
              c.category_id || null,
              c.component_label_en.trim(),
              c.slot_number || i + 1,
              parseFloat(c.default_quantity) || 1,
              c.is_required !== false,
              c.is_modifiable !== false,
              i + 1,
            ]
          );

          if (Array.isArray(c.modification_rules)) {
            for (const r of c.modification_rules) {
              await client.query(
                `INSERT INTO thali_modification_rules 
                  (component_id, modification_type, price_adjustment, adjustment_basis, is_allowed)
                 VALUES ($1, $2, $3, $4, $5)`,
                [
                  cRes.rows[0].id,
                  r.modification_type,
                  parseFloat(r.price_adjustment) || 0,
                  r.adjustment_basis || "fixed",
                  r.is_allowed !== false,
                ]
              );
            }
          }
        }
      }

      await client.query("COMMIT");
      return res.status(201).json({ success: true, template });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner createTemplate error:", error);
      return res.status(500).json({ success: false, message: "Error creating thali template" });
    } finally {
      client.release();
    }
  },

  // 5. Daily Menus
  getDailyMenus: async (req, res) => {
    try {
      const result = await db.query(
        `SELECT dm.*, 
          (SELECT COUNT(*) FROM daily_menu_items WHERE daily_menu_id = dm.id) as item_count
         FROM daily_menus dm
         WHERE dm.restaurant_id = $1
         ORDER BY dm.menu_date DESC LIMIT 14`,
        [req.restaurant.id]
      );
      return res.json({ success: true, menus: result.rows });
    } catch (error) {
      console.error("Owner getDailyMenus error:", error);
      return res.status(500).json({ success: false, message: "Error fetching daily menus" });
    }
  },

  getDailyMenuByDate: async (req, res) => {
    try {
      const { date } = req.params; // YYYY-MM-DD
      const menuRes = await db.query(
        "SELECT * FROM daily_menus WHERE restaurant_id = $1 AND menu_date = $2",
        [req.restaurant.id, date]
      );

      if (menuRes.rowCount === 0) {
        return res.json({ success: true, menu: null });
      }

      const menu = menuRes.rows[0];

      // Fetch items
      const itemsRes = await db.query(
        `SELECT dmi.*, tt.name_en as template_name
         FROM daily_menu_items dmi
         LEFT JOIN thali_templates tt ON tt.id = dmi.thali_template_id
         WHERE dmi.daily_menu_id = $1
         ORDER BY dmi.display_order ASC`,
        [menu.id]
      );

      const items = [];
      for (const item of itemsRes.rows) {
        const compsRes = await db.query(
          `SELECT dmc.*, fi.name_en as food_name, fi.price as food_price
           FROM daily_menu_item_components dmc
           LEFT JOIN food_items fi ON fi.id = dmc.food_item_id
           WHERE dmc.daily_menu_item_id = $1
           ORDER BY dmc.display_order ASC, dmc.slot_number ASC`,
          [item.id]
        );

        const compIds = compsRes.rows.map((c) => c.id);
        let rulesMap = {};
        if (compIds.length > 0) {
          const rulesRes = await db.query(
            "SELECT * FROM daily_menu_modification_rules WHERE daily_menu_item_id = $1",
            [item.id]
          );
          rulesRes.rows.forEach((r) => {
            if (!rulesMap[r.component_id]) rulesMap[r.component_id] = [];
            rulesMap[r.component_id].push(r);
          });
        }

        const components = compsRes.rows.map((c) => ({
          ...c,
          modification_rules: rulesMap[c.id] || [],
        }));

        items.push({
          ...item,
          components,
        });
      }

      return res.json({ success: true, menu: { ...menu, items } });
    } catch (error) {
      console.error("Owner getDailyMenuByDate error:", error);
      return res.status(500).json({ success: false, message: "Error fetching daily menu" });
    }
  },

  // Create or copy daily menu draft
  createDailyMenuDraft: async (req, res) => {
    const client = await db.getClient();
    try {
      const { menu_date, copy_from_date, template_id } = req.body;

      if (!menu_date) {
        return res.status(400).json({ success: false, message: "Menu date is required" });
      }

      // Check existing menu for date
      const existing = await client.query(
        "SELECT id, status FROM daily_menus WHERE restaurant_id = $1 AND menu_date = $2",
        [req.restaurant.id, menu_date]
      );

      if (existing.rowCount > 0) {
        return res.status(400).json({
          success: false,
          message: `A menu for date ${menu_date} already exists (${existing.rows[0].status})`,
        });
      }

      await client.query("BEGIN");

      const menuRes = await client.query(
        `INSERT INTO daily_menus (restaurant_id, menu_date, status)
         VALUES ($1, $2, 'draft') RETURNING *`,
        [req.restaurant.id, menu_date]
      );
      const newMenu = menuRes.rows[0];

      // If copying from previous date
      if (copy_from_date) {
        const prevMenuRes = await client.query(
          "SELECT id FROM daily_menus WHERE restaurant_id = $1 AND menu_date = $2",
          [req.restaurant.id, copy_from_date]
        );

        if (prevMenuRes.rowCount > 0) {
          const prevMenuId = prevMenuRes.rows[0].id;
          const prevItems = await client.query(
            "SELECT * FROM daily_menu_items WHERE daily_menu_id = $1",
            [prevMenuId]
          );

          for (const pItem of prevItems.rows) {
            const newItemRes = await client.query(
              `INSERT INTO daily_menu_items 
                (daily_menu_id, thali_template_id, name_en_snapshot, price, is_available, display_order)
               VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
              [
                newMenu.id,
                pItem.thali_template_id,
                pItem.name_en_snapshot,
                pItem.price,
                pItem.is_available,
                pItem.display_order,
              ]
            );
            const newItemId = newItemRes.rows[0].id;

            const prevComps = await client.query(
              "SELECT * FROM daily_menu_item_components WHERE daily_menu_item_id = $1",
              [pItem.id]
            );

            const compMap = {};
            for (const pComp of prevComps.rows) {
              const newCompRes = await client.query(
                `INSERT INTO daily_menu_item_components 
                  (daily_menu_item_id, food_item_id, component_name_snapshot, slot_number, quantity, is_required, is_modifiable, is_muted, display_order)
                 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING id`,
                [
                  newItemId,
                  pComp.food_item_id,
                  pComp.component_name_snapshot,
                  pComp.slot_number,
                  pComp.quantity,
                  pComp.is_required,
                  pComp.is_modifiable,
                  pComp.is_muted,
                  pComp.display_order,
                ]
              );
              compMap[pComp.id] = newCompRes.rows[0].id;
            }

            const prevRules = await client.query(
              "SELECT * FROM daily_menu_modification_rules WHERE daily_menu_item_id = $1",
              [pItem.id]
            );

            for (const pRule of prevRules.rows) {
              const mappedCompId = compMap[pRule.component_id];
              if (mappedCompId) {
                await client.query(
                  `INSERT INTO daily_menu_modification_rules 
                    (daily_menu_item_id, component_id, modification_type, price_adjustment, adjustment_basis, is_allowed)
                   VALUES ($1, $2, $3, $4, $5, $6)`,
                  [
                    newItemId,
                    mappedCompId,
                    pRule.modification_type,
                    pRule.price_adjustment,
                    pRule.adjustment_basis,
                    pRule.is_allowed,
                  ]
                );
              }
            }
          }
        }
      } else if (template_id) {
        // Initialize from template
        const tRes = await client.query(
          "SELECT * FROM thali_templates WHERE id = $1 AND restaurant_id = $2",
          [template_id, req.restaurant.id]
        );

        if (tRes.rowCount > 0) {
          const tmpl = tRes.rows[0];
          const itemRes = await client.query(
            `INSERT INTO daily_menu_items (daily_menu_id, thali_template_id, name_en_snapshot, price, is_available, display_order)
             VALUES ($1, $2, $3, $4, TRUE, 1) RETURNING id`,
            [newMenu.id, tmpl.id, tmpl.name_en, tmpl.standard_price]
          );
          const newItemId = itemRes.rows[0].id;

          const comps = await client.query(
            "SELECT * FROM thali_template_components WHERE thali_template_id = $1",
            [tmpl.id]
          );

          for (const c of comps.rows) {
            await client.query(
              `INSERT INTO daily_menu_item_components 
                (daily_menu_item_id, food_item_id, component_name_snapshot, slot_number, quantity, is_required, is_modifiable, display_order)
               VALUES ($1, NULL, $2, $3, $4, $5, $6, $7)`,
              [newItemId, c.component_label_en, c.slot_number, c.default_quantity, c.is_required, c.is_modifiable, c.display_order]
            );
          }
        }
      }

      await client.query("COMMIT");
      return res.status(201).json({ success: true, menu: newMenu });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner createDailyMenuDraft error:", error);
      return res.status(500).json({ success: false, message: "Error creating daily menu draft" });
    } finally {
      client.release();
    }
  },

  // Publish daily menu
  publishDailyMenu: async (req, res) => {
    try {
      const { id } = req.params;

      // Verify menu belongs to this restaurant and has items
      const checkRes = await db.query(
        "SELECT * FROM daily_menus WHERE id = $1 AND restaurant_id = $2",
        [id, req.restaurant.id]
      );

      if (checkRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Daily menu not found" });
      }

      const countRes = await db.query(
        "SELECT COUNT(*) FROM daily_menu_items WHERE daily_menu_id = $1",
        [id]
      );

      if (parseInt(countRes.rows[0].count, 10) === 0) {
        return res.status(400).json({
          success: false,
          message: "Cannot publish an empty menu. Add at least one Thali item first.",
        });
      }

      const result = await db.query(
        `UPDATE daily_menus 
         SET status = 'published', published_at = NOW(), updated_at = NOW() 
         WHERE id = $1 RETURNING *`,
        [id]
      );

      return res.json({
        success: true,
        message: "Daily menu published successfully! Customers can now order.",
        menu: result.rows[0],
      });
    } catch (error) {
      console.error("Owner publishDailyMenu error:", error);
      return res.status(500).json({ success: false, message: "Error publishing daily menu" });
    }
  },

  // 6. Orders
  getOrders: async (req, res) => {
    try {
      const { status } = req.query; // 'pending', 'delivered', 'cancelled'
      let query = `
        SELECT o.*, 
          u.name as customer_name, u.phone as customer_phone,
          p.payment_method, p.payment_status, p.verification_status, p.amount as payment_amount,
          p.verified_at, p.refund_status
        FROM orders o
        JOIN users u ON u.id = o.customer_id
        LEFT JOIN payments p ON p.order_id = o.id
        WHERE o.restaurant_id = $1
      `;
      const params = [req.restaurant.id];

      if (status) {
        query += ` AND o.order_status = $2`;
        params.push(status);
      }

      query += ` ORDER BY o.created_at DESC`;

      const ordersRes = await db.query(query, params);
      const orderIds = ordersRes.rows.map((o) => o.id);

      let itemsMap = {};
      if (orderIds.length > 0) {
        const itemsRes = await db.query(
          `SELECT oi.* 
           FROM order_items oi
           WHERE oi.order_id = ANY($1)`,
          [orderIds]
        );

        for (const item of itemsRes.rows) {
          if (!itemsMap[item.order_id]) itemsMap[item.order_id] = [];
          itemsMap[item.order_id].push(item);
        }
      }

      const orders = ordersRes.rows.map((o) => ({
        ...o,
        items: itemsMap[o.id] || [],
      }));

      return res.json({ success: true, orders });
    } catch (error) {
      console.error("Owner getOrders error:", error);
      return res.status(500).json({ success: false, message: "Error fetching orders" });
    }
  },

  // COD single action: Delivered & Payment Received
  deliverCodOrder: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;

      await client.query("BEGIN");

      // Verify order is pending and belongs to restaurant
      const orderRes = await client.query(
        "SELECT * FROM orders WHERE id = $1 AND restaurant_id = $2 FOR UPDATE",
        [id, req.restaurant.id]
      );

      if (orderRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Order not found" });
      }

      const order = orderRes.rows[0];
      if (order.order_status !== "pending") {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: `Cannot deliver order that is already ${order.order_status}`,
        });
      }

      // Check payment
      const pRes = await client.query(
        "SELECT * FROM payments WHERE order_id = $1 FOR UPDATE",
        [id]
      );
      if (pRes.rowCount === 0 || pRes.rows[0].payment_method !== "cash") {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: "This action is only valid for Cash on Delivery orders",
        });
      }

      // Mark order delivered
      const updatedOrder = (
        await client.query(
          `UPDATE orders 
           SET order_status = 'delivered', delivered_at = NOW() 
           WHERE id = $1 RETURNING *`,
          [id]
        )
      ).rows[0];

      // Mark payment paid
      await client.query(
        `UPDATE payments 
         SET payment_status = 'paid', updated_at = NOW() 
         WHERE order_id = $1`,
        [id]
      );

      // Audit event
      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'order_delivered_cod_paid', 'order', $3, '{}'::jsonb)`,
        [req.user.id, req.restaurant.id, id]
      );

      await client.query("COMMIT");
      return res.json({
        success: true,
        message: "Order marked delivered & cash payment recorded as paid!",
        order: updatedOrder,
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner deliverCodOrder error:", error);
      return res.status(500).json({ success: false, message: "Error completing COD delivery" });
    } finally {
      client.release();
    }
  },

  // Mark as Delivered (for online UPI verified orders)
  deliverOnlineOrder: async (req, res) => {
    try {
      const { id } = req.params;

      // Verify payment is paid
      const pRes = await db.query(
        "SELECT * FROM payments WHERE order_id = $1 AND payment_method = 'upi'",
        [id]
      );

      if (pRes.rowCount === 0) {
        return res.status(400).json({ success: false, message: "UPI payment not found for this order" });
      }

      if (pRes.rows[0].payment_status !== "paid") {
        return res.status(400).json({
          success: false,
          message: "Cannot mark order delivered before UPI payment is verified and paid",
        });
      }

      const updatedOrder = await db.query(
        `UPDATE orders 
         SET order_status = 'delivered', delivered_at = NOW() 
         WHERE id = $1 AND restaurant_id = $2 AND order_status = 'pending' 
         RETURNING *`,
        [id, req.restaurant.id]
      );

      if (updatedOrder.rowCount === 0) {
        return res.status(400).json({ success: false, message: "Order not found or not in pending status" });
      }

      return res.json({
        success: true,
        message: "Order marked as delivered successfully!",
        order: updatedOrder.rows[0],
      });
    } catch (error) {
      console.error("Owner deliverOnlineOrder error:", error);
      return res.status(500).json({ success: false, message: "Error marking order delivered" });
    }
  },

  // Manually verify UPI payment
  verifyUpiPayment: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params; // order_id
      const { note } = req.body;

      await client.query("BEGIN");

      const pRes = await client.query(
        `SELECT p.*, o.restaurant_id 
         FROM payments p
         JOIN orders o ON o.id = p.order_id
         WHERE p.order_id = $1 AND o.restaurant_id = $2 FOR UPDATE`,
        [id, req.restaurant.id]
      );

      if (pRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Payment not found" });
      }

      const payment = pRes.rows[0];
      if (payment.payment_method !== "upi") {
        await client.query("ROLLBACK");
        return res.status(400).json({ success: false, message: "Only UPI payments can be verified" });
      }

      const updatedP = await client.query(
        `UPDATE payments 
         SET verification_status = 'verified', payment_status = 'paid', 
             verified_by = $1, verified_at = NOW(), verification_note = $2, updated_at = NOW()
         WHERE id = $3 RETURNING *`,
        [req.user.id, note || "Owner verified receipt via bank/UPI app", payment.id]
      );

      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'upi_payment_verified_by_owner', 'payment', $3, $4)`,
        [req.user.id, req.restaurant.id, payment.id, JSON.stringify({ note })]
      );

      await client.query("COMMIT");

      return res.json({
        success: true,
        message: "UPI payment verified! Order confirmed for delivery.",
        payment: updatedP.rows[0],
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner verifyUpiPayment error:", error);
      return res.status(500).json({ success: false, message: "Error verifying payment" });
    } finally {
      client.release();
    }
  },

  // Cancel order (initiated by customer call, performed by owner)
  cancelOrder: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;
      const { reason } = req.body;

      await client.query("BEGIN");

      const orderRes = await client.query(
        "SELECT * FROM orders WHERE id = $1 AND restaurant_id = $2 FOR UPDATE",
        [id, req.restaurant.id]
      );

      if (orderRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Order not found" });
      }

      const order = orderRes.rows[0];
      if (order.order_status !== "pending") {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: `Cannot cancel an order that is already ${order.order_status}`,
        });
      }

      const updated = await client.query(
        `UPDATE orders 
         SET order_status = 'cancelled', cancelled_by = $1, cancellation_reason = $2, cancelled_at = NOW()
         WHERE id = $3 RETURNING *`,
        [req.user.id, reason ? reason.trim() : "Cancelled after discussion with customer", id]
      );

      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'order_cancelled', 'order', $3, $4)`,
        [req.user.id, req.restaurant.id, id, JSON.stringify({ reason })]
      );

      await client.query("COMMIT");

      return res.json({
        success: true,
        message: "Order cancelled successfully.",
        order: updated.rows[0],
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner cancelOrder error:", error);
      return res.status(500).json({ success: false, message: "Error cancelling order" });
    } finally {
      client.release();
    }
  },

  // 7. Daily Reports
  getDailyReports: async (req, res) => {
    try {
      const reports = await db.query(
        `SELECT 
          o.created_at::DATE as service_date,
          COUNT(*) as total_orders,
          COUNT(*) FILTER (WHERE o.order_status = 'delivered') as delivered_orders,
          COUNT(*) FILTER (WHERE o.order_status = 'cancelled') as cancelled_orders,
          COALESCE(SUM(o.total_amount), 0) as gross_order_value,
          COALESCE(SUM(o.total_amount) FILTER (WHERE o.order_status = 'delivered' AND p.payment_status = 'paid'), 0) as collected_sales,
          COALESCE(SUM(o.total_amount) FILTER (WHERE o.order_status = 'cancelled'), 0) as cancelled_value
         FROM orders o
         LEFT JOIN payments p ON p.order_id = o.id
         WHERE o.restaurant_id = $1
         GROUP BY o.created_at::DATE
         ORDER BY service_date DESC`,
        [req.restaurant.id]
      );

      return res.json({ success: true, reports: reports.rows });
    } catch (error) {
      console.error("Owner getDailyReports error:", error);
      return res.status(500).json({ success: false, message: "Error generating reports" });
    }
  },
};

module.exports = OwnerController;
