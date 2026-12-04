const fs = require("fs");
const path = require("path");
const db = require("../config/db");
const translationService = require("../services/translationService");
const NotificationService = require("../services/notificationService");
const { safeUnlinkDiskPath, safeDeleteUploadIfUnreferenced } = require("../middlewares/upload");
const { normalizeEmail, isValidEmail } = require("../utils/validation");

const getTodayDateString = (tz = "Asia/Kolkata") => {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: tz,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(new Date());
};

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
        if (upi_id && upi_id.trim()) {
          const vpaRegex = /^[\w.\-]+@[\w.\-]+$/;
          if (!vpaRegex.test(upi_id.trim())) {
            return res.status(400).json({ success: false, message: "Invalid UPI ID format (e.g., username@bank)" });
          }
        }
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
      if (req.body.auto_upi_verification_enabled !== undefined) {
        updates.push(`auto_upi_verification_enabled = $${idx++}`);
        values.push(Boolean(req.body.auto_upi_verification_enabled));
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
        `SELECT fi.*, fc.name_en as category_name, ac.name as addon_category_name
         FROM food_items fi
         LEFT JOIN food_categories fc ON fc.id = fi.category_id
         LEFT JOIN addon_categories ac ON ac.id = fi.addon_category_id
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
      const { name_en, description_en, category_id, addon_category_id, price, pieces, is_visible, is_available, photo_url, translations } = req.body;

      if (!name_en) {
        return res.status(400).json({ success: false, message: "Item name in English is required" });
      }

      const numPieces = parseInt(pieces, 10) > 0 ? parseInt(pieces, 10) : 1;

      await client.query("BEGIN");

      const itemRes = await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, addon_category_id, name_en, description_en, price, pieces, is_visible, is_available, photo_url)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) RETURNING *`,
        [
          req.restaurant.id,
          category_id || null,
          addon_category_id || null,
          name_en.trim(),
          description_en ? description_en.trim() : null,
          parseFloat(price) || 0,
          numPieces,
          is_visible !== false,
          is_available !== false,
          photo_url ? photo_url.trim() : null,
        ]
      );
      const item = itemRes.rows[0];

      // Auto-populate Hindi and Gujarati translations
      await translationService.ensureTranslations(client, "food_item", item.id, item.name_en, item.description_en);

      // Save explicit manual translations if provided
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
      const { name_en, description_en, category_id, addon_category_id, price, pieces, is_visible, is_available, photo_url, translations } = req.body;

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
      if (addon_category_id !== undefined) {
        updates.push(`addon_category_id = $${idx++}`);
        values.push(addon_category_id || null);
      }
      if (price !== undefined) {
        updates.push(`price = $${idx++}`);
        values.push(parseFloat(price) || 0);
      }
      if (pieces !== undefined) {
        const numPieces = parseInt(pieces, 10) > 0 ? parseInt(pieces, 10) : 1;
        updates.push(`pieces = $${idx++}`);
        values.push(numPieces);
      }
      if (is_visible !== undefined) {
        updates.push(`is_visible = $${idx++}`);
        values.push(!!is_visible);
      }
      if (is_available !== undefined) {
        updates.push(`is_available = $${idx++}`);
        values.push(!!is_available);
      }
      if (photo_url !== undefined) {
        updates.push(`photo_url = $${idx++}`);
        values.push(photo_url ? photo_url.trim() : null);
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

      // Auto-update translations if name or description changed
      if (name_en || description_en !== undefined) {
        await translationService.ensureTranslations(
          client,
          "food_item",
          itemRes.rows[0].id,
          itemRes.rows[0].name_en,
          itemRes.rows[0].description_en
        );
      }

      // Update explicit manual translations if provided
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

  deleteFoodItem: async (req, res) => {
    try {
      const { id } = req.params;
      // Soft-delete to preserve historical order snapshots and relational integrity
      const result = await db.query(
        `UPDATE food_items 
         SET is_active = FALSE, is_visible = FALSE, updated_at = NOW() 
         WHERE id = $1 AND restaurant_id = $2 AND is_active = TRUE RETURNING *`,
        [id, req.restaurant.id]
      );

      if (result.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Add-on item not found" });
      }

      return res.json({
        success: true,
        message: "Add-on deleted successfully",
        item: result.rows[0],
      });
    } catch (error) {
      console.error("Owner deleteFoodItem error:", error);
      return res.status(500).json({ success: false, message: "Error deleting add-on item" });
    }
  },

  toggleFoodItemVisibility: async (req, res) => {
    try {
      const { id } = req.params;
      const { is_visible } = req.body;

      const result = await db.query(
        `UPDATE food_items 
         SET is_visible = $1, updated_at = NOW() 
         WHERE id = $2 AND restaurant_id = $3 AND is_active = TRUE RETURNING *`,
        [is_visible !== false, id, req.restaurant.id]
      );

      if (result.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Add-on item not found" });
      }

      return res.json({
        success: true,
        message: `Add-on is now ${result.rows[0].is_visible ? "visible" : "invisible"} to customers`,
        item: result.rows[0],
      });
    } catch (error) {
      console.error("Owner toggleFoodItemVisibility error:", error);
      return res.status(500).json({ success: false, message: "Error updating add-on visibility" });
    }
  },

  // Dish Photo Support (Backend Only)
  uploadDishPhoto: async (req, res) => {
    try {
      const { id } = req.params;
      if (!req.file) {
        return res.status(400).json({ success: false, message: "No image file provided" });
      }

      // Check item ownership
      const itemRes = await db.query(
        "SELECT * FROM food_items WHERE id = $1 AND restaurant_id = $2 AND is_active = TRUE",
        [id, req.restaurant.id]
      );
      if (itemRes.rowCount === 0) {
        if (req.file.path && fs.existsSync(req.file.path)) {
          try {
            fs.unlinkSync(req.file.path);
          } catch (_) {}
        }
        return res.status(404).json({ success: false, message: "Food item not found or unauthorized" });
      }

      const oldPhotoUrl = itemRes.rows[0].photo_url;
      const newPhotoUrl = `/uploads/dishes/${req.file.filename}`;

      await db.query(
        "UPDATE food_items SET photo_url = $1, updated_at = NOW() WHERE id = $2 AND restaurant_id = $3",
        [newPhotoUrl, id, req.restaurant.id]
      );

      // Clean up old file if exists
      if (oldPhotoUrl && oldPhotoUrl.startsWith("/uploads/dishes/")) {
        const oldPath = path.join(__dirname, "..", oldPhotoUrl);
        if (fs.existsSync(oldPath)) {
          try {
            fs.unlinkSync(oldPath);
          } catch (_) {}
        }
      }

      return res.json({ success: true, photo_url: newPhotoUrl });
    } catch (error) {
      console.error("Owner uploadDishPhoto error:", error);
      return res.status(500).json({ success: false, message: "Error uploading dish photo" });
    }
  },

  deleteDishPhoto: async (req, res) => {
    try {
      const { id } = req.params;
      const itemRes = await db.query(
        "SELECT * FROM food_items WHERE id = $1 AND restaurant_id = $2 AND is_active = TRUE",
        [id, req.restaurant.id]
      );
      if (itemRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Food item not found or unauthorized" });
      }

      const oldPhotoUrl = itemRes.rows[0].photo_url;
      await db.query(
        "UPDATE food_items SET photo_url = NULL, updated_at = NOW() WHERE id = $1 AND restaurant_id = $2",
        [id, req.restaurant.id]
      );

      if (oldPhotoUrl && oldPhotoUrl.startsWith("/uploads/dishes/")) {
        const oldPath = path.join(__dirname, "..", oldPhotoUrl);
        if (fs.existsSync(oldPath)) {
          try {
            fs.unlinkSync(oldPath);
          } catch (_) {}
        }
      }

      return res.json({ success: true, message: "Dish photo removed" });
    } catch (error) {
      console.error("Owner deleteDishPhoto error:", error);
      return res.status(500).json({ success: false, message: "Error deleting dish photo" });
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

  getTemplateById: async (req, res) => {
    try {
      const { id } = req.params;
      const tRes = await db.query(
        "SELECT * FROM thali_templates WHERE id = $1 AND restaurant_id = $2 AND is_active = TRUE",
        [id, req.restaurant.id]
      );

      if (tRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Template not found" });
      }

      const template = tRes.rows[0];
      const compsRes = await db.query(
        `SELECT tc.*, fc.name_en as category_name
         FROM thali_template_components tc
         LEFT JOIN food_categories fc ON fc.id = tc.category_id
         WHERE tc.thali_template_id = $1
         ORDER BY tc.display_order ASC, tc.slot_number ASC`,
        [template.id]
      );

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

      return res.json({ success: true, template: { ...template, components } });
    } catch (error) {
      console.error("Owner getTemplateById error:", error);
      return res.status(500).json({ success: false, message: "Error fetching template details" });
    }
  },

  createTemplate: async (req, res) => {
    const client = await db.getClient();
    try {
      const { name_en, standard_price, description, components } = req.body;

      if (!name_en || !name_en.trim() || standard_price === undefined) {
        return res.status(400).json({ success: false, message: "Template name and price are required" });
      }

      const parsedPrice = parseFloat(standard_price);
      if (isNaN(parsedPrice) || parsedPrice < 0) {
        return res.status(400).json({ success: false, message: "Price must be a valid non-negative number" });
      }

      await client.query("BEGIN");

      const tRes = await client.query(
        `INSERT INTO thali_templates (restaurant_id, name_en, standard_price, description)
         VALUES ($1, $2, $3, $4) RETURNING *`,
        [req.restaurant.id, name_en.trim(), parsedPrice, description ? description.trim() : null]
      );
      const template = tRes.rows[0];

      const createdComponents = [];
      if (Array.isArray(components)) {
        for (let i = 0; i < components.length; i++) {
          const c = components[i];
          const label = (c.component_label_en || c.component_name || "").trim();
          if (!label) continue;

          const cRes = await client.query(
            `INSERT INTO thali_template_components 
              (thali_template_id, category_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING *`,
            [
              template.id,
              c.category_id || null,
              label,
              c.slot_number || i + 1,
              parseFloat(c.default_quantity || c.quantity) || 1,
              c.is_required !== false,
              c.is_modifiable !== false,
              i + 1,
            ]
          );
          createdComponents.push(cRes.rows[0]);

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

      // Auto-populate Hindi and Gujarati translations for template
      await translationService.ensureTranslations(
        client,
        "thali_template",
        template.id,
        template.name_en,
        template.description
      );

      await client.query("COMMIT");
      return res.status(201).json({
        success: true,
        template: { ...template, components: createdComponents },
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner createTemplate error:", error);
      return res.status(500).json({ success: false, message: "Error creating thali template" });
    } finally {
      client.release();
    }
  },

  updateTemplate: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;
      const { name_en, standard_price, description, components } = req.body;

      // Verify template belongs to this restaurant
      const checkRes = await client.query(
        "SELECT * FROM thali_templates WHERE id = $1 AND restaurant_id = $2 AND is_active = TRUE",
        [id, req.restaurant.id]
      );

      if (checkRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Template not found" });
      }

      if (name_en !== undefined && (!name_en || !name_en.trim())) {
        return res.status(400).json({ success: false, message: "Template name cannot be empty" });
      }

      let parsedPrice;
      if (standard_price !== undefined) {
        parsedPrice = parseFloat(standard_price);
        if (isNaN(parsedPrice) || parsedPrice < 0) {
          return res.status(400).json({ success: false, message: "Price must be a valid non-negative number" });
        }
      }

      await client.query("BEGIN");

      const updateFields = [];
      const values = [];
      let idx = 1;

      if (name_en !== undefined) {
        updateFields.push(`name_en = $${idx++}`);
        values.push(name_en.trim());
      }
      if (parsedPrice !== undefined) {
        updateFields.push(`standard_price = $${idx++}`);
        values.push(parsedPrice);
      }
      if (description !== undefined) {
        updateFields.push(`description = $${idx++}`);
        values.push(description ? description.trim() : null);
      }

      updateFields.push(`updated_at = NOW()`);
      values.push(id, req.restaurant.id);

      const updatedTRes = await client.query(
        `UPDATE thali_templates SET ${updateFields.join(", ")} WHERE id = $${idx++} AND restaurant_id = $${idx++} RETURNING *`,
        values
      );
      const updatedTemplate = updatedTRes.rows[0];

      if (Array.isArray(components)) {
        // Delete old modification rules and components
        await client.query(
          "DELETE FROM thali_modification_rules WHERE component_id IN (SELECT id FROM thali_template_components WHERE thali_template_id = $1)",
          [id]
        );
        await client.query(
          "DELETE FROM thali_template_components WHERE thali_template_id = $1",
          [id]
        );

        for (let i = 0; i < components.length; i++) {
          const c = components[i];
          const label = (c.component_label_en || c.component_name || "").trim();
          if (!label) continue;

          const cRes = await client.query(
            `INSERT INTO thali_template_components 
              (thali_template_id, category_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING id`,
            [
              id,
              c.category_id || null,
              label,
              c.slot_number || i + 1,
              parseFloat(c.default_quantity || c.quantity) || 1,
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

      // Auto-populate Hindi and Gujarati translations for template
      await translationService.ensureTranslations(
        client,
        "thali_template",
        updatedTemplate.id,
        updatedTemplate.name_en,
        updatedTemplate.description
      );

      await client.query("COMMIT");

      // Fetch components for response
      const compsRes = await client.query(
        `SELECT tc.*, fc.name_en as category_name
         FROM thali_template_components tc
         LEFT JOIN food_categories fc ON fc.id = tc.category_id
         WHERE tc.thali_template_id = $1
         ORDER BY tc.display_order ASC, tc.slot_number ASC`,
        [id]
      );

      return res.json({
        success: true,
        message: "Thali template updated successfully",
        template: {
          ...updatedTemplate,
          components: compsRes.rows,
        },
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner updateTemplate error:", error);
      return res.status(500).json({ success: false, message: "Error updating thali template" });
    } finally {
      client.release();
    }
  },

  // 5. Daily Menus
  getDailyMenus: async (req, res) => {
    try {
      const result = await db.query(
        `SELECT dm.*, 
          (SELECT COUNT(*) FROM daily_menu_items WHERE daily_menu_id = dm.id) as item_count,
          (SELECT COUNT(*) FROM daily_menu_item_components dmc JOIN daily_menu_items dmi ON dmi.id = dmc.daily_menu_item_id WHERE dmi.daily_menu_id = dm.id) as component_count,
          (SELECT name_en_snapshot FROM daily_menu_items WHERE daily_menu_id = dm.id ORDER BY display_order ASC LIMIT 1) as name_en_snapshot,
          (SELECT price FROM daily_menu_items WHERE daily_menu_id = dm.id ORDER BY display_order ASC LIMIT 1) as price
         FROM daily_menus dm
         WHERE dm.restaurant_id = $1
         ORDER BY dm.menu_date DESC, dm.id DESC`,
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
        "SELECT * FROM daily_menus WHERE restaurant_id = $1 AND menu_date = $2 ORDER BY id ASC",
        [req.restaurant.id, date]
      );

      if (menuRes.rowCount === 0) {
        return res.json({ success: true, menu: null, menus: [] });
      }

      const menus = [];
      for (const menu of menuRes.rows) {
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

        menus.push({ ...menu, items });
      }

      return res.json({ success: true, menus, menu: menus[0] });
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
      } else {
        // Initialize from specified template or fallback to restaurant's template
        let targetTemplateId = template_id;
        if (!targetTemplateId) {
          const defT = await client.query(
            "SELECT id FROM thali_templates WHERE restaurant_id = $1 AND is_active = TRUE ORDER BY id ASC LIMIT 1",
            [req.restaurant.id]
          );
          if (defT.rowCount > 0) {
            targetTemplateId = defT.rows[0].id;
          } else {
            // Auto-create standard starter template if restaurant has none
            const newTmplRes = await client.query(
              `INSERT INTO thali_templates (restaurant_id, name_en, standard_price, is_active)
               VALUES ($1, 'Standard Daily Thali', 120.00, TRUE) RETURNING id`,
              [req.restaurant.id]
            );
            targetTemplateId = newTmplRes.rows[0].id;
            const starterComponents = [
              { label: 'Phulka Roti (4 pcs)', slot: 1, qty: 4, order: 1 },
              { label: 'Dry Sabzi', slot: 2, qty: 1, order: 2 },
              { label: 'Gravy Sabzi', slot: 3, qty: 1, order: 3 },
              { label: 'Dal / Kadhi', slot: 4, qty: 1, order: 4 },
              { label: 'Steamed Rice', slot: 5, qty: 1, order: 5 },
            ];
            for (const sc of starterComponents) {
              await client.query(
                `INSERT INTO thali_template_components 
                  (thali_template_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
                 VALUES ($1, $2, $3, $4, TRUE, TRUE, $5)`,
                [targetTemplateId, sc.label, sc.slot, sc.qty, sc.order]
              );
            }
          }
        }

        if (targetTemplateId) {
          const tRes = await client.query(
            "SELECT * FROM thali_templates WHERE id = $1 AND restaurant_id = $2",
            [targetTemplateId, req.restaurant.id]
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

      const compCountRes = await db.query(
        `SELECT COUNT(*) FROM daily_menu_item_components dmc
         JOIN daily_menu_items dmi ON dmi.id = dmc.daily_menu_item_id
         WHERE dmi.daily_menu_id = $1`,
        [id]
      );

      if (parseInt(compCountRes.rows[0].count, 10) === 0) {
        return res.status(400).json({
          success: false,
          message: "The thali is empty!",
        });
      }

      const result = await db.query(
        `UPDATE daily_menus 
         SET status = 'published', published_at = NOW(), updated_at = NOW() 
         WHERE id = $1 RETURNING *`,
        [id]
      );

      // Notify customers linked to this restaurant
      try {
        await NotificationService.notifyNewMenuPosted(db, {
          dailyMenu: result.rows[0],
          restaurant: req.restaurant,
        });
      } catch (notifErr) {
        console.error("Error notifying customers of new menu:", notifErr);
      }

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

  // Unpublish daily menu
  unpublishDailyMenu: async (req, res) => {
    try {
      const { id } = req.params;

      // Verify menu belongs to this restaurant
      const checkRes = await db.query(
        "SELECT * FROM daily_menus WHERE id = $1 AND restaurant_id = $2",
        [id, req.restaurant.id]
      );

      if (checkRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Daily menu not found" });
      }

      const menu = checkRes.rows[0];
      if (menu.status !== "published") {
        return res.status(400).json({
          success: false,
          message: "Menu is not currently published",
        });
      }

      const result = await db.query(
        `UPDATE daily_menus 
         SET status = 'draft', published_at = NULL, updated_at = NOW() 
         WHERE id = $1 RETURNING *`,
        [id]
      );

      return res.json({
        success: true,
        message: "Daily menu unpublished successfully! Customers can no longer place new orders for it.",
        menu: result.rows[0],
      });
    } catch (error) {
      console.error("Owner unpublishDailyMenu error:", error);
      return res.status(500).json({ success: false, message: "Error unpublishing daily menu" });
    }
  },

  deleteDailyMenuDraft: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;

      await client.query("BEGIN");

      // Verify menu belongs to this restaurant
      const checkRes = await client.query(
        "SELECT * FROM daily_menus WHERE id = $1 AND restaurant_id = $2",
        [id, req.restaurant.id]
      );

      if (checkRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.status(404).json({ success: false, message: "Daily menu not found" });
      }

      const menu = checkRes.rows[0];
      if (menu.status !== "draft") {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: "Only draft menus can be deleted",
        });
      }

      // Check if any orders have been placed referencing this menu
      const orderCheck = await client.query(
        `SELECT 1 FROM order_items oi
         JOIN daily_menu_items dmi ON dmi.id = oi.daily_menu_item_id
         WHERE dmi.daily_menu_id = $1 LIMIT 1`,
        [id]
      );

      if (orderCheck.rowCount > 0) {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: "Cannot delete a menu that has associated orders",
        });
      }

      // 1. Delete modification rules for this menu's items
      await client.query(
        `DELETE FROM daily_menu_modification_rules
         WHERE daily_menu_item_id IN (SELECT id FROM daily_menu_items WHERE daily_menu_id = $1)`,
        [id]
      );

      // 2. Delete components for this menu's items
      await client.query(
        `DELETE FROM daily_menu_item_components
         WHERE daily_menu_item_id IN (SELECT id FROM daily_menu_items WHERE daily_menu_id = $1)`,
        [id]
      );

      // 3. Delete translations
      await client.query(
        `DELETE FROM content_translations
         WHERE content_type = 'daily_menu_item'
           AND content_id IN (SELECT id FROM daily_menu_items WHERE daily_menu_id = $1)`,
        [id]
      );

      // 4. Delete daily_menu_items
      await client.query("DELETE FROM daily_menu_items WHERE daily_menu_id = $1", [id]);

      // 5. Delete daily_menu
      await client.query("DELETE FROM daily_menus WHERE id = $1", [id]);

      await client.query("COMMIT");
      return res.json({ success: true, message: "Draft menu deleted successfully" });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner deleteDailyMenuDraft error:", error);
      return res.status(500).json({ success: false, message: "Error deleting draft menu" });
    } finally {
      client.release();
    }
  },

  // Get daily menu by ID
  getDailyMenuById: async (req, res) => {
    try {
      const { id } = req.params;
      const menuRes = await db.query(
        "SELECT * FROM daily_menus WHERE id = $1 AND restaurant_id = $2",
        [id, req.restaurant.id]
      );

      if (menuRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Daily menu not found" });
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
      console.error("Owner getDailyMenuById error:", error);
      return res.status(500).json({ success: false, message: "Error fetching daily menu details" });
    }
  },

  // Update daily menu (works for both draft and published menus)
  updateDailyMenu: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;
      const { thali_template_id, price, name_en_snapshot, components } = req.body;

      // Verify menu belongs to this restaurant
      const checkRes = await client.query(
        "SELECT * FROM daily_menus WHERE id = $1 AND restaurant_id = $2",
        [id, req.restaurant.id]
      );

      if (checkRes.rowCount === 0) {
        return res.status(404).json({ success: false, message: "Daily menu not found" });
      }

      let parsedPrice;
      if (price !== undefined) {
        parsedPrice = parseFloat(price);
        if (isNaN(parsedPrice) || parsedPrice < 0) {
          return res.status(400).json({ success: false, message: "Price must be a valid non-negative number" });
        }
      }

      await client.query("BEGIN");

      // Update menu timestamp
      await client.query("UPDATE daily_menus SET updated_at = NOW() WHERE id = $1", [id]);

      // Find or create daily menu item
      const itemRes = await client.query(
        "SELECT * FROM daily_menu_items WHERE daily_menu_id = $1 ORDER BY display_order ASC LIMIT 1",
        [id]
      );

      let dmiId;
      if (itemRes.rowCount > 0) {
        dmiId = itemRes.rows[0].id;
        const updates = [];
        const vals = [];
        let vIdx = 1;

        if (parsedPrice !== undefined) {
          updates.push(`price = $${vIdx++}`);
          vals.push(parsedPrice);
        }
        if (name_en_snapshot !== undefined && name_en_snapshot.trim()) {
          updates.push(`name_en_snapshot = $${vIdx++}`);
          vals.push(name_en_snapshot.trim());
        }
        if (thali_template_id !== undefined) {
          updates.push(`thali_template_id = $${vIdx++}`);
          vals.push(thali_template_id ? parseInt(thali_template_id, 10) : null);
        }

        if (updates.length > 0) {
          updates.push(`updated_at = NOW()`);
          vals.push(dmiId);
          await client.query(
            `UPDATE daily_menu_items SET ${updates.join(", ")} WHERE id = $${vIdx}`,
            vals
          );
        }
      } else {
        const insertRes = await client.query(
          `INSERT INTO daily_menu_items (daily_menu_id, thali_template_id, name_en_snapshot, price, is_available, display_order)
           VALUES ($1, $2, $3, $4, TRUE, 1) RETURNING id`,
          [id, thali_template_id || null, (name_en_snapshot || "Daily Thali").trim(), parsedPrice || 0]
        );
        dmiId = insertRes.rows[0].id;
      }

      // If components provided, replace components
      if (Array.isArray(components)) {
        await client.query("DELETE FROM daily_menu_modification_rules WHERE daily_menu_item_id = $1", [dmiId]);
        await client.query("DELETE FROM daily_menu_item_components WHERE daily_menu_item_id = $1", [dmiId]);

        for (let i = 0; i < components.length; i++) {
          const c = components[i];
          const label = (c.component_name || c.component_name_snapshot || c.component_label_en || c.food_name || "").trim();
          if (!label) continue;

          const compRes = await client.query(
            `INSERT INTO daily_menu_item_components 
              (daily_menu_item_id, food_item_id, component_name_snapshot, slot_number, quantity, is_required, is_modifiable, is_muted, display_order)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING id`,
            [
              dmiId,
              c.food_item_id || null,
              label,
              c.slot_number || i + 1,
              parseFloat(c.quantity || c.default_quantity) || 1,
              c.is_required !== false,
              c.is_modifiable !== false,
              c.is_muted === true,
              i + 1,
            ]
          );

          if (Array.isArray(c.modification_rules)) {
            for (const r of c.modification_rules) {
              await client.query(
                `INSERT INTO daily_menu_modification_rules 
                  (daily_menu_item_id, component_id, modification_type, price_adjustment, adjustment_basis, is_allowed)
                 VALUES ($1, $2, $3, $4, $5, $6)`,
                [
                  dmiId,
                  compRes.rows[0].id,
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

      // Fetch updated menu details
      const updatedMenuRes = await db.query("SELECT * FROM daily_menus WHERE id = $1", [id]);
      const compsRes = await db.query(
        "SELECT * FROM daily_menu_item_components WHERE daily_menu_item_id = $1 ORDER BY display_order ASC",
        [dmiId]
      );

      return res.json({
        success: true,
        message: "Daily menu updated successfully",
        menu: {
          ...updatedMenuRes.rows[0],
          items: [
            {
              id: dmiId,
              price: parsedPrice,
              name_en_snapshot,
              components: compsRes.rows,
            },
          ],
        },
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner updateDailyMenu error:", error);
      return res.status(500).json({ success: false, message: "Error updating daily menu" });
    } finally {
      client.release();
    }
  },

  // 6. Orders
  getOrders: async (req, res) => {
    try {
      const { status, date } = req.query; // 'pending', 'delivered', 'cancelled', and optional YYYY-MM-DD
      let query = `
        SELECT o.*, 
          COALESCE(u.name, o.guest_customer_name, 'New Customer') as customer_name,
          COALESCE(u.phone, o.guest_contact_phone, '') as customer_phone,
          p.payment_method, p.payment_status, p.verification_status, p.amount as payment_amount,
          p.verified_at, p.refund_status
        FROM orders o
        LEFT JOIN users u ON u.id = o.customer_id
        LEFT JOIN payments p ON p.order_id = o.id
        WHERE o.restaurant_id = $1
      `;
      const params = [req.restaurant.id];
      let idx = 2;

      if (status) {
        query += ` AND o.order_status = $${idx++}`;
        params.push(status);
      }

      if (date) {
        query += ` AND (o.created_at AT TIME ZONE 'Asia/Kolkata')::DATE = $${idx++}::DATE`;
        params.push(date);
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
        customer_id: o.customer_id || 1,
        user_id: o.customer_id || 1,
        customer_name: o.customer_name || 'New Customer',
        customer_phone: o.customer_phone || '',
        is_manual_order: Boolean(o.is_manual_order),
        status: o.order_status,
        total_price: o.total_amount,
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

  // Automatic UPI payment verification from notification listener
  processUpiNotificationEvent: async (req, res) => {
    const client = await db.getClient();
    try {
      const { amount, transaction_ref, sender_name, raw_text } = req.body;
      const numAmount = parseFloat(amount);

      if (isNaN(numAmount) || numAmount <= 0) {
        return res.status(400).json({ success: false, message: "Valid positive amount is required" });
      }

      // Check if auto-verification is enabled for this restaurant
      if (!req.restaurant.auto_upi_verification_enabled) {
        return res.status(403).json({
          success: false,
          message: "Automatic UPI verification is disabled for this restaurant",
        });
      }

      await client.query("BEGIN");

      // Find candidate pending UPI payment for this restaurant matching amount
      const cleanRef = transaction_ref ? transaction_ref.toString().trim() : null;

      const pRes = await client.query(
        `SELECT p.*, o.id as order_id, o.customer_id
         FROM payments p
         JOIN orders o ON o.id = p.order_id
         WHERE o.restaurant_id = $1
           AND p.payment_method = 'upi'
           AND p.verification_status = 'pending'
           AND ABS(p.amount - $2) < 0.01
         ORDER BY
           CASE WHEN $3::text IS NOT NULL AND p.transaction_reference IS NOT NULL AND p.transaction_reference ILIKE ('%' || $3::text || '%') THEN 0 ELSE 1 END,
           o.id DESC
         LIMIT 1
         FOR UPDATE`,
        [req.restaurant.id, numAmount, cleanRef]
      );

      if (pRes.rowCount === 0) {
        await client.query("ROLLBACK");
        return res.json({
          success: true,
          matched: false,
          message: `Notification event received for ₹${numAmount.toFixed(2)}, but no matching pending UPI order was found.`,
        });
      }

      const payment = pRes.rows[0];

      const note = `Auto-verified via device notification listener${cleanRef ? ` (UTR: ${cleanRef})` : ""}${sender_name ? ` from ${sender_name}` : ""}`;

      const updatedP = await client.query(
        `UPDATE payments 
         SET verification_status = 'verified',
             payment_status = 'paid',
             transaction_reference = COALESCE($1, transaction_reference),
             verified_by = $2,
             verified_at = NOW(),
             verification_note = $3,
             updated_at = NOW()
         WHERE id = $4
         RETURNING *`,
        [cleanRef, req.user.id, note, payment.id]
      );

      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'upi_payment_auto_verified_by_listener', 'payment', $3, $4)`,
        [
          req.user.id,
          req.restaurant.id,
          payment.id,
          JSON.stringify({ amount: numAmount, transaction_ref: cleanRef, sender_name, raw_text }),
        ]
      );

      await client.query("COMMIT");

      return res.json({
        success: true,
        matched: true,
        order_id: payment.order_id,
        message: `Order #${payment.order_id} (₹${numAmount.toFixed(2)}) auto-verified successfully!`,
        payment: updatedP.rows[0],
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner processUpiNotificationEvent error:", error);
      return res.status(500).json({ success: false, message: "Error processing notification event" });
    } finally {
      client.release();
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

      // Notify customer and owner of cancellation
      try {
        await NotificationService.notifyOrderCancelled(client, {
          order: updated.rows[0],
          restaurant: req.restaurant,
          customerId: order.customer_id,
          reason,
        });
      } catch (notifErr) {
        console.error("Error sending order cancelled notification:", notifErr);
      }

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

  // Revive / Restore cancelled order back to active/pending status
  reviveOrder: async (req, res) => {
    const client = await db.getClient();
    try {
      const { id } = req.params;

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
      if (order.order_status !== "cancelled") {
        await client.query("ROLLBACK");
        return res.status(400).json({
          success: false,
          message: `Cannot revive order with status '${order.order_status}'. Only cancelled orders can be revived.`,
        });
      }

      const updated = await client.query(
        `UPDATE orders 
         SET order_status = 'pending', cancelled_by = NULL, cancellation_reason = NULL, cancelled_at = NULL
         WHERE id = $1 RETURNING *`,
        [id]
      );

      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'order_revived', 'order', $3, $4)`,
        [req.user.id, req.restaurant.id, id, JSON.stringify({ previous_status: "cancelled", restored_status: "pending" })]
      );

      // Notify restaurant owner of order revival
      try {
        await NotificationService.notifyOrderRevived(client, {
          order: updated.rows[0],
          restaurant: req.restaurant,
        });
      } catch (notifErr) {
        console.error("Error sending order revived notification:", notifErr);
      }

      await client.query("COMMIT");

      return res.json({
        success: true,
        message: "Order revived successfully and restored to pending status.",
        order: updated.rows[0],
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner reviveOrder error:", error);
      return res.status(500).json({ success: false, message: "Error reviving order" });
    } finally {
      client.release();
    }
  },

  // 7. Menu History
  getMenuHistory: async (req, res) => {
    try {
      const restaurantId = req.restaurant.id;
      const page = Math.max(1, parseInt(req.query.page, 10) || 1);
      const limit = Math.min(100, Math.max(1, parseInt(req.query.limit, 10) || 30));
      const offset = (page - 1) * limit;

      const menusRes = await db.query(
        `SELECT dm.id, dm.menu_date, dm.status, dm.published_at, dm.created_at,
                (SELECT COUNT(*) FROM daily_menu_items WHERE daily_menu_id = dm.id) as item_count,
                (SELECT dmi.name_en_snapshot FROM daily_menu_items dmi WHERE dmi.daily_menu_id = dm.id ORDER BY dmi.display_order ASC LIMIT 1) as name_en_snapshot,
                (SELECT dmi.price FROM daily_menu_items dmi WHERE dmi.daily_menu_id = dm.id ORDER BY dmi.display_order ASC LIMIT 1) as price
         FROM daily_menus dm
         WHERE dm.restaurant_id = $1
         ORDER BY dm.menu_date DESC, dm.id DESC
         LIMIT $2 OFFSET $3`,
        [restaurantId, limit, offset]
      );

      const countRes = await db.query(
        "SELECT COUNT(*) FROM daily_menus WHERE restaurant_id = $1",
        [restaurantId]
      );

      return res.json({
        success: true,
        menus: menusRes.rows,
        pagination: {
          page,
          limit,
          total: parseInt(countRes.rows[0].count, 10),
          pages: Math.ceil(parseInt(countRes.rows[0].count, 10) / limit),
        },
      });
    } catch (error) {
      console.error("Owner getMenuHistory error:", error);
      return res.status(500).json({ success: false, message: "Error fetching menu history" });
    }
  },

  // 8. Daily Reports
  getDailyReports: async (req, res) => {
    try {
      const reports = await db.query(
        `SELECT 
          (o.created_at AT TIME ZONE 'Asia/Kolkata')::DATE as service_date,
          COUNT(*) as total_orders,
          COUNT(*) FILTER (WHERE o.order_status = 'delivered') as delivered_orders,
          COUNT(*) FILTER (WHERE o.order_status = 'cancelled') as cancelled_orders,
          COALESCE(SUM(o.total_amount), 0) as gross_order_value,
          COALESCE(
            SUM(
              CASE
                WHEN o.order_status = 'delivered' AND p.payment_status = 'paid' THEN o.total_amount
                WHEN o.order_status = 'delivered' AND COALESCE(p.payment_status, 'pending') <> 'paid' THEN
                  LEAST(o.total_amount, COALESCE((
                    SELECT SUM(l.amount)
                    FROM customer_balance_ledger l
                    WHERE l.order_id = o.id AND l.entry_type = 'collection_credit'
                  ), 0))
                ELSE 0
              END
            ),
            0
          ) as collected_sales,
          COALESCE(SUM(o.total_amount) FILTER (WHERE o.order_status = 'cancelled'), 0) as cancelled_value
         FROM orders o
         LEFT JOIN payments p ON p.order_id = o.id
         WHERE o.restaurant_id = $1
         GROUP BY (o.created_at AT TIME ZONE 'Asia/Kolkata')::DATE
         ORDER BY service_date DESC`,
        [req.restaurant.id]
      );

      return res.json({ success: true, reports: reports.rows });
    } catch (error) {
      console.error("Owner getDailyReports error:", error);
      return res.status(500).json({ success: false, message: "Error generating reports" });
    }
  },

  // 9. Manual Orders & Customer Lookup
  getCustomers: async (req, res) => {
    try {
      const { search } = req.query;
      const restaurantId = req.restaurant.id;

      // Fetch customers linked to this restaurant (via orders) + balances + avatar_url
      let query = `
        SELECT DISTINCT u.id, u.name, u.phone, u.avatar_url, u.is_active, u.created_at,
               COALESCE(cb.balance, 0) as balance
        FROM users u
        JOIN orders o ON o.customer_id = u.id AND o.restaurant_id = $1
        LEFT JOIN customer_balances cb ON cb.customer_id = u.id AND cb.restaurant_id = $1
        WHERE u.role = 'customer' AND u.is_active = TRUE
      `;
      const params = [restaurantId];
      if (search && search.trim().length > 0) {
        query += ` AND (u.name ILIKE $2 OR u.phone ILIKE $2)`;
        params.push(`%${search.trim()}%`);
      }
      query += ` ORDER BY u.name ASC, u.id ASC`;
      const result = await db.query(query, params);
      return res.json({ success: true, customers: result.rows });
    } catch (error) {
      console.error("Owner getCustomers error:", error);
      return res.status(500).json({ success: false, message: "Error fetching customers" });
    }
  },

  createManualOrder: async (req, res) => {
    const client = await db.getClient();
    try {
      if (req.restaurant.approval_status !== "approved") {
        return res.status(403).json({
          success: false,
          message: "Restaurant is not approved or currently inactive",
        });
      }

      const {
        is_new_customer,
        customer_id,
        guest_name,
        guest_phone,
        items,
        addons,
        payment_method = "cash",
        payment_status = "pending",
        delivery_address,
        delivery_instructions,
      } = req.body;

      if (!["cash", "upi"].includes(payment_method)) {
        return res.status(400).json({
          success: false,
          message: "Valid payment method ('cash' or 'upi') is required",
        });
      }

      if ((!items || items.length === 0) && (!addons || addons.length === 0)) {
        return res.status(400).json({
          success: false,
          message: "Your order must contain at least one item",
        });
      }

      const restaurantId = req.restaurant.id;
      const isGuest = Boolean(is_new_customer);

      let customerObj = null;
      let dbCustomerId = null;
      let guestCustomerName = null;
      let guestContactPhone = null;

      if (isGuest) {
        dbCustomerId = null;
        guestCustomerName = guest_name && guest_name.trim() ? guest_name.trim() : "New Customer";
        guestContactPhone = guest_phone && guest_phone.trim() ? guest_phone.trim() : null;
      } else {
        if (!customer_id) {
          return res.status(400).json({
            success: false,
            message: "Customer ID is required for existing customer order",
          });
        }

        const custRes = await client.query(
          "SELECT id, name, phone, preferred_language FROM users WHERE id = $1 AND role = 'customer' AND is_active = TRUE",
          [customer_id]
        );

        if (custRes.rowCount === 0) {
          return res.status(400).json({
            success: false,
            message: "Invalid customer selected",
          });
        }
        customerObj = custRes.rows[0];
        dbCustomerId = customerObj.id;
      }

      await client.query("BEGIN");

      // Verify today's published menu exists if thali items are ordered
      const todayStr = getTodayDateString();
      if (Array.isArray(items) && items.length > 0) {
        const anyMenuRes = await client.query(
          "SELECT id FROM daily_menus WHERE restaurant_id = $1 AND (menu_date = $2 OR menu_date = (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Kolkata')::DATE) AND status = 'published' LIMIT 1",
          [restaurantId, todayStr]
        );

        if (anyMenuRes.rowCount === 0) {
          await client.query("ROLLBACK");
          return res.status(400).json({
            success: false,
            message: "Today's menu is no longer available for ordering",
          });
        }
      }

      // Authoritative pricing calculations
      let calculatedSubtotal = 0;
      const orderItemsToInsert = [];

      // Process Thali items
      if (Array.isArray(items)) {
        for (const itm of items) {
          const qty = parseInt(itm.quantity, 10);
          if (isNaN(qty) || qty <= 0) continue;

          const dmiRes = await client.query(
            `SELECT dmi.* FROM daily_menu_items dmi
             JOIN daily_menus dm ON dm.id = dmi.daily_menu_id
             WHERE dmi.id = $1 AND dm.restaurant_id = $2
             AND (dm.menu_date = $3 OR dm.menu_date = (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Kolkata')::DATE)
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

      const resolvedAddress = delivery_address && delivery_address.address_line
        ? delivery_address
        : {
            recipient_name: isGuest ? guestCustomerName : customerObj.name,
            phone: isGuest ? (guestContactPhone || "") : customerObj.phone,
            address_line: "Manual Call-in / Counter Order",
          };

      // 1. Insert order
      const orderRes = await client.query(
        `INSERT INTO orders 
          (customer_id, restaurant_id, order_status, is_manual_order, order_source, created_by_user_id,
           guest_customer_name, guest_contact_phone, delivery_address_snapshot, delivery_instructions,
           subtotal, discount_amount, delivery_charge, total_amount)
         VALUES ($1, $2, 'pending', TRUE, 'manual', $3, $4, $5, $6, $7, $8, $9, $10, $11)
         RETURNING *`,
        [
          dbCustomerId,
          restaurantId,
          req.user.id,
          guestCustomerName,
          guestContactPhone,
          JSON.stringify(resolvedAddress),
          delivery_instructions ? delivery_instructions.trim() : null,
          calculatedSubtotal,
          discountAmount,
          deliveryCharge,
          totalAmount,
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

        for (const adj of item.adjustments) {
          await client.query(
            `INSERT INTO order_item_price_adjustments (order_item_id, adjustment_type, description_snapshot, amount)
             VALUES ($1, $2, $3, $4)`,
            [orderItemId, adj.adjustment_type, adj.description_snapshot, adj.amount]
          );
        }
      }

      // 3. Insert payment record
      const isPaid = payment_status === "paid";
      let paymentRecord = null;
      if (payment_method === "cash") {
        const pRes = await client.query(
          `INSERT INTO payments 
            (order_id, payment_method, payment_status, verification_status, amount, verified_at)
           VALUES ($1, 'cash', $2, 'not_required', $3, $4) RETURNING *`,
          [order.id, isPaid ? "paid" : "pending", totalAmount, isPaid ? new Date() : null]
        );
        paymentRecord = pRes.rows[0];
      } else {
        const pRes = await client.query(
          `INSERT INTO payments 
            (order_id, payment_method, payment_status, verification_status, amount, provider_name, verified_at)
           VALUES ($1, 'upi', $2, $3, $4, 'Direct UPI', $5) RETURNING *`,
          [
            order.id,
            isPaid ? "paid" : "pending",
            isPaid ? "verified" : "pending",
            totalAmount,
            isPaid ? new Date() : null,
          ]
        );
        paymentRecord = pRes.rows[0];
      }

      // 4. Audit event
      await client.query(
        `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
         VALUES ($1, $2, 'order_created_manual', 'order', $3, $4)`,
        [
          req.user.id,
          restaurantId,
          order.id,
          JSON.stringify({
            is_new_customer: isGuest,
            customer_id: dbCustomerId,
            total_amount: totalAmount,
            created_by: req.user.id,
          }),
        ]
      );

      // 5. Notify customer if existing user
      if (customerObj) {
        try {
          await NotificationService.notifyOrderPlaced(client, {
            order: { ...order, payment_method },
            restaurant: req.restaurant,
            customer: customerObj,
          });
        } catch (notifErr) {
          console.error("Error creating manual order notification:", notifErr);
        }
      }

      await client.query("COMMIT");

      const formattedOrder = {
        ...order,
        customer_id: order.customer_id || 1,
        user_id: order.customer_id || 1,
        customer_name: isGuest ? guestCustomerName : customerObj.name,
        customer_phone: isGuest ? (guestContactPhone || "") : customerObj.phone,
        status: order.order_status,
        total_price: order.total_amount,
        is_manual_order: true,
        items: orderItemsToInsert,
      };

      return res.status(201).json({
        success: true,
        message: "Manual order created successfully",
        order: formattedOrder,
        payment: paymentRecord,
      });
    } catch (error) {
      await client.query("ROLLBACK");
      console.error("Owner createManualOrder error:", error);
      return res.status(500).json({ success: false, message: "Error creating manual order" });
    } finally {
      client.release();
    }
  },
};

// ============================================================
// New methods added in Change 9
// ============================================================

// Restaurant Photo
OwnerController.uploadRestaurantPhoto = async (req, res) => {
  if (!req.file) {
    return res.status(400).json({ success: false, message: "No photo provided" });
  }
  const newPhotoUrl = `/uploads/restaurants/${req.file.filename}`;
  try {
    const restRes = await db.query("SELECT photo_url FROM restaurants WHERE id = $1", [req.restaurant.id]);
    const oldPhoto = restRes.rows[0]?.photo_url;

    const updated = await db.query(
      "UPDATE restaurants SET photo_url = $1, updated_at = NOW() WHERE id = $2 RETURNING *",
      [newPhotoUrl, req.restaurant.id]
    );

    if (oldPhoto && oldPhoto !== newPhotoUrl) {
      await safeDeleteUploadIfUnreferenced(db, oldPhoto);
    }

    return res.json({
      success: true,
      message: "Restaurant photo uploaded successfully",
      photo_url: newPhotoUrl,
      restaurant: updated.rows[0],
    });
  } catch (error) {
    safeUnlinkDiskPath(req.file.path);
    console.error("uploadRestaurantPhoto error:", error);
    return res.status(500).json({ success: false, message: "Error uploading restaurant photo" });
  }
};

OwnerController.deleteRestaurantPhoto = async (req, res) => {
  try {
    const restRes = await db.query("SELECT photo_url FROM restaurants WHERE id = $1", [req.restaurant.id]);
    const oldPhoto = restRes.rows[0]?.photo_url;

    const updated = await db.query(
      "UPDATE restaurants SET photo_url = NULL, updated_at = NOW() WHERE id = $1 RETURNING *",
      [req.restaurant.id]
    );

    if (oldPhoto) {
      await safeDeleteUploadIfUnreferenced(db, oldPhoto);
    }

    return res.json({
      success: true,
      message: "Restaurant photo removed",
      restaurant: updated.rows[0],
    });
  } catch (error) {
    console.error("deleteRestaurantPhoto error:", error);
    return res.status(500).json({ success: false, message: "Error deleting restaurant photo" });
  }
};

// Addon Categories
OwnerController.getAddonCategories = async (req, res) => {
  try {
    const result = await db.query(
      "SELECT * FROM addon_categories WHERE restaurant_id = $1 ORDER BY sort_order ASC, name ASC",
      [req.restaurant.id]
    );
    return res.json({ success: true, categories: result.rows });
  } catch (error) {
    console.error("getAddonCategories error:", error);
    return res.status(500).json({ success: false, message: "Error fetching addon categories" });
  }
};

OwnerController.createAddonCategory = async (req, res) => {
  try {
    const { name, sort_order = 0 } = req.body;
    if (!name || !name.trim()) return res.status(400).json({ success: false, message: "Category name is required" });
    const result = await db.query(
      "INSERT INTO addon_categories (restaurant_id, name, sort_order) VALUES ($1, $2, $3) RETURNING *",
      [req.restaurant.id, name.trim(), sort_order]
    );
    return res.status(201).json({ success: true, category: result.rows[0] });
  } catch (error) {
    if (error.code === "23505") return res.status(400).json({ success: false, message: "A category with this name already exists" });
    console.error("createAddonCategory error:", error);
    return res.status(500).json({ success: false, message: "Error creating addon category" });
  }
};

OwnerController.updateAddonCategory = async (req, res) => {
  try {
    const { id } = req.params;
    const { name, sort_order } = req.body;
    const updates = []; const values = []; let idx = 1;
    if (name) { updates.push(`name = $${idx++}`); values.push(name.trim()); }
    if (sort_order !== undefined) { updates.push(`sort_order = $${idx++}`); values.push(sort_order); }
    if (updates.length === 0) return res.status(400).json({ success: false, message: "Nothing to update" });
    updates.push(`updated_at = NOW()`);
    values.push(id); values.push(req.restaurant.id);
    const result = await db.query(
      `UPDATE addon_categories SET ${updates.join(", ")} WHERE id = $${idx++} AND restaurant_id = $${idx} RETURNING *`,
      values
    );
    if (result.rowCount === 0) return res.status(404).json({ success: false, message: "Category not found" });
    return res.json({ success: true, category: result.rows[0] });
  } catch (error) {
    console.error("updateAddonCategory error:", error);
    return res.status(500).json({ success: false, message: "Error updating addon category" });
  }
};

OwnerController.deleteAddonCategory = async (req, res) => {
  const client = await db.getClient();
  try {
    const { id } = req.params;
    const { move_to } = req.query; // optional: move items to another category

    // Confirm category belongs to this restaurant
    const catRes = await client.query("SELECT * FROM addon_categories WHERE id = $1 AND restaurant_id = $2", [id, req.restaurant.id]);
    if (catRes.rowCount === 0) return res.status(404).json({ success: false, message: "Category not found" });

    const itemCount = await client.query("SELECT COUNT(*) FROM food_items WHERE addon_category_id = $1 AND is_active = TRUE", [id]);
    const count = parseInt(itemCount.rows[0].count, 10);

    await client.query("BEGIN");

    if (count > 0) {
      if (move_to) {
        // Move items to another category
        const targetCat = await client.query("SELECT id FROM addon_categories WHERE id = $1 AND restaurant_id = $2", [move_to, req.restaurant.id]);
        if (targetCat.rowCount === 0) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Target category not found" });
        }
        await client.query("UPDATE food_items SET addon_category_id = $1 WHERE addon_category_id = $2", [move_to, id]);
      } else {
        // Unassign items from this category
        await client.query("UPDATE food_items SET addon_category_id = NULL WHERE addon_category_id = $1", [id]);
      }
    }

    await client.query("DELETE FROM addon_categories WHERE id = $1", [id]);
    await client.query("COMMIT");
    return res.json({ success: true, message: "Category deleted", items_affected: count });
  } catch (error) {
    await client.query("ROLLBACK");
    console.error("deleteAddonCategory error:", error);
    return res.status(500).json({ success: false, message: "Error deleting addon category" });
  } finally {
    client.release();
  }
};

OwnerController.toggleAddonCategoryVisibility = async (req, res) => {
  const client = await db.getClient();
  try {
    const { id } = req.params;
    const { is_visible } = req.body;
    if (typeof is_visible !== "boolean") return res.status(400).json({ success: false, message: "is_visible (boolean) is required" });

    await client.query("BEGIN");
    const catRes = await client.query(
      "UPDATE addon_categories SET is_visible = $1, updated_at = NOW() WHERE id = $2 AND restaurant_id = $3 RETURNING *",
      [is_visible, id, req.restaurant.id]
    );
    if (catRes.rowCount === 0) {
      await client.query("ROLLBACK");
      return res.status(404).json({ success: false, message: "Category not found" });
    }

    // If hiding category, make all items invisible
    if (!is_visible) {
      await client.query("UPDATE food_items SET is_visible = FALSE WHERE addon_category_id = $1 AND restaurant_id = $2", [id, req.restaurant.id]);
    }

    await client.query("COMMIT");
    return res.json({ success: true, category: catRes.rows[0] });
  } catch (error) {
    await client.query("ROLLBACK");
    console.error("toggleAddonCategoryVisibility error:", error);
    return res.status(500).json({ success: false, message: "Error updating category visibility" });
  } finally {
    client.release();
  }
};

// Delivered & Pending
OwnerController.deliverPendingOrder = async (req, res) => {
  const orderId = parseInt(req.params.id, 10);
  if (isNaN(orderId) || orderId <= 0) {
    return res.status(400).json({ success: false, message: "Invalid order ID" });
  }

  const client = await db.getClient();
  try {
    await client.query("BEGIN");

    // Lock only the orders row first (never FOR UPDATE across nullable LEFT JOIN)
    const orderRes = await client.query(
      "SELECT * FROM orders WHERE id = $1 AND restaurant_id = $2 FOR UPDATE",
      [orderId, req.restaurant.id]
    );

    if (orderRes.rowCount === 0) {
      await client.query("ROLLBACK");
      return res.status(404).json({ success: false, message: "Order not found" });
    }

    const order = orderRes.rows[0];
    if (order.order_status === "cancelled") {
      await client.query("ROLLBACK");
      return res.status(400).json({
        success: false,
        message: "Cannot mark a cancelled order as delivered",
      });
    }

    // Query payments separately with row lock
    const pRes = await client.query(
      "SELECT * FROM payments WHERE order_id = $1 FOR UPDATE",
      [orderId]
    );
    const paymentRows = pRes.rows;

    const orderIdempotencyKey = `pending_${orderId}_${req.restaurant.id}`;
    const existingLedgerRes = await client.query(
      "SELECT * FROM customer_balance_ledger WHERE idempotency_key = $1",
      [orderIdempotencyKey]
    );

    const totalAmount = parseFloat(order.total_amount);
    const paidFromPayments = paymentRows
      .filter((p) => p.payment_status === "paid")
      .reduce((acc, p) => acc + parseFloat(p.amount || 0), 0);

    let alreadyPaid = paidFromPayments;
    if (alreadyPaid === 0) {
      const creditRes = await client.query(
        `SELECT COALESCE(SUM(amount), 0) as collected
         FROM customer_balance_ledger
         WHERE order_id = $1 AND entry_type = 'collection_credit'`,
        [orderId]
      );
      alreadyPaid = parseFloat(creditRes.rows[0].collected || 0);
    }

    const outstanding = Math.max(0, Math.round((totalAmount - alreadyPaid) * 100) / 100);

    // Idempotent retry protection: if already marked Delivered & Pending and still unpaid,
    // return success without duplicate debit. If already settled/paid, reject with 400.
    if (order.order_status === "delivered") {
      if (existingLedgerRes.rowCount > 0 && outstanding > 0) {
        let currentBalance = null;
        if (order.customer_id) {
          const balRes = await client.query(
            "SELECT balance FROM customer_balances WHERE restaurant_id = $1 AND customer_id = $2",
            [req.restaurant.id, order.customer_id]
          );
          currentBalance = balRes.rowCount > 0 ? parseFloat(balRes.rows[0].balance) : 0;
        }
        await client.query("COMMIT");
        return res.json({
          success: true,
          already_processed: true,
          message: "Order is already marked as Delivered & Pending.",
          order,
          outstanding_amount: outstanding,
          customer_balance: currentBalance,
        });
      }

      await client.query("ROLLBACK");
      return res.status(400).json({
        success: false,
        message: "Order has already been marked as delivered and paid",
      });
    }

    // Mark order delivered (keep payment pending; never mark unpaid orders as paid)
    const updatedOrder = (
      await client.query(
        "UPDATE orders SET order_status = 'delivered', delivered_at = NOW() WHERE id = $1 RETURNING *",
        [orderId]
      )
    ).rows[0];

    let updatedCustomerBalance = null;
    if (outstanding > 0) {
      const insertedLedger = await client.query(
        `INSERT INTO customer_balance_ledger 
          (restaurant_id, customer_id, guest_name, guest_phone, entry_type, amount, order_id, note, created_by, idempotency_key)
         VALUES ($1, $2, $3, $4, 'pending_debit', $5, $6, $7, $8, $9)
         ON CONFLICT (idempotency_key) DO NOTHING
         RETURNING id`,
        [
          req.restaurant.id,
          order.customer_id || null,
          order.guest_customer_name || null,
          order.guest_contact_phone || null,
          outstanding,
          orderId,
          `Delivered & Pending: ₹${outstanding.toFixed(2)} outstanding`,
          req.user.id,
          orderIdempotencyKey,
        ]
      );

      if (insertedLedger.rowCount > 0 && order.customer_id) {
        const balUpsert = await client.query(
          `INSERT INTO customer_balances (restaurant_id, customer_id, balance, updated_at)
           VALUES ($1, $2, $3, NOW())
           ON CONFLICT (restaurant_id, customer_id)
           DO UPDATE SET balance = ROUND((customer_balances.balance + $3)::numeric, 2), updated_at = NOW()
           RETURNING balance`,
          [req.restaurant.id, order.customer_id, outstanding]
        );
        updatedCustomerBalance = parseFloat(balUpsert.rows[0].balance);
      }
    }

    await client.query(
      `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
       VALUES ($1, $2, 'order_delivered_pending', 'order', $3, $4::jsonb)`,
      [req.user.id, req.restaurant.id, orderId, JSON.stringify({ outstanding_amount: outstanding })]
    );

    await client.query("COMMIT");
    return res.json({
      success: true,
      message: "Order marked as delivered. Outstanding amount recorded.",
      order: updatedOrder,
      outstanding_amount: outstanding,
      customer_balance: updatedCustomerBalance,
    });
  } catch (error) {
    try {
      await client.query("ROLLBACK");
    } catch (_) {}
    console.error("deliverPendingOrder error:", error);
    return res.status(500).json({ success: false, message: "Error completing delivery" });
  } finally {
    client.release();
  }
};

// Customer details with balance and orders
OwnerController.getCustomerDetails = async (req, res) => {
  try {
    const customerId = parseInt(req.params.customerId, 10);
    if (isNaN(customerId) || customerId <= 0) {
      return res.status(400).json({ success: false, message: "Invalid customer ID" });
    }
    const restaurantId = req.restaurant.id;

    // Customer info
    const custRes = await db.query(
      "SELECT id, name, phone, avatar_url, is_active, created_at FROM users WHERE id = $1 AND role = 'customer'",
      [customerId]
    );
    if (custRes.rowCount === 0) return res.status(404).json({ success: false, message: "Customer not found" });
    const customer = custRes.rows[0];

    // Balance
    const balRes = await db.query(
      "SELECT balance FROM customer_balances WHERE restaurant_id = $1 AND customer_id = $2",
      [restaurantId, customerId]
    );
    const balance = balRes.rowCount > 0 ? parseFloat(balRes.rows[0].balance) : 0;

    // Orders for this restaurant with accurate paid and outstanding amounts
    const ordersRes = await db.query(
      `SELECT o.id, o.created_at, o.order_status, o.total_amount, o.delivered_at,
              p.payment_method, p.payment_status, p.amount as payment_record_amount,
              COALESCE((
                SELECT SUM(l.amount)
                FROM customer_balance_ledger l
                WHERE l.order_id = o.id AND l.entry_type = 'collection_credit'
              ), 0) as ledger_collected
       FROM orders o
       LEFT JOIN payments p ON p.order_id = o.id
       WHERE o.customer_id = $1 AND o.restaurant_id = $2
       ORDER BY o.created_at DESC`,
      [customerId, restaurantId]
    );

    const orders = ordersRes.rows.map((o) => {
      const totalAmt = parseFloat(o.total_amount || 0);
      const isPaid = o.payment_status === "paid";
      const collected = isPaid
        ? parseFloat(o.payment_record_amount || totalAmt)
        : parseFloat(o.ledger_collected || 0);
      const amountPaid = Math.min(totalAmt, Math.max(0, Math.round(collected * 100) / 100));
      const outstanding =
        o.order_status === "cancelled"
          ? 0
          : Math.max(0, Math.round((totalAmt - amountPaid) * 100) / 100);
      return {
        ...o,
        amount_paid: amountPaid,
        outstanding_amount: outstanding,
      };
    });

    // Ledger history
    const ledgerRes = await db.query(
      "SELECT * FROM customer_balance_ledger WHERE restaurant_id = $1 AND customer_id = $2 ORDER BY created_at DESC LIMIT 50",
      [restaurantId, customerId]
    );

    return res.json({
      success: true,
      customer,
      balance,
      orders,
      ledger: ledgerRes.rows,
    });
  } catch (error) {
    console.error("getCustomerDetails error:", error);
    return res.status(500).json({ success: false, message: "Error fetching customer details" });
  }
};

// Collect payment from customer (with FIFO allocation & idempotency)
OwnerController.collectCustomerPayment = async (req, res) => {
  const customerId = parseInt(req.params.customerId, 10);
  if (isNaN(customerId) || customerId <= 0) {
    return res.status(400).json({ success: false, message: "Invalid customer ID" });
  }

  const client = await db.getClient();
  try {
    const { amount, note, payment_method = "cash", idempotency_key: bodyIdempKey } = req.body;
    const clientIdempKey = req.headers["idempotency-key"] || bodyIdempKey;
    const restaurantId = req.restaurant.id;

    const collectAmount = Math.round(parseFloat(amount) * 100) / 100;
    if (isNaN(collectAmount) || collectAmount <= 0) {
      return res.status(400).json({ success: false, message: "Amount must be greater than zero" });
    }

    await client.query("BEGIN");

    // Check explicit client idempotency key to avoid duplicate payment collection on retry
    const safeClientKey = clientIdempKey
      ? `collect_${customerId}_${restaurantId}_${String(clientIdempKey).slice(0, 64)}`
      : null;

    if (safeClientKey) {
      const priorRes = await client.query(
        "SELECT * FROM customer_balance_ledger WHERE restaurant_id = $1 AND customer_id = $2 AND idempotency_key LIKE $3",
        [restaurantId, customerId, `${safeClientKey}%`]
      );
      if (priorRes.rowCount > 0) {
        const balRes = await client.query(
          "SELECT balance FROM customer_balances WHERE restaurant_id = $1 AND customer_id = $2",
          [restaurantId, customerId]
        );
        const curBal = balRes.rowCount > 0 ? parseFloat(balRes.rows[0].balance) : 0;
        const prevCollected = priorRes.rows.reduce((s, r) => s + parseFloat(r.amount || 0), 0);
        await client.query("COMMIT");
        return res.json({
          success: true,
          already_processed: true,
          message: "Payment already recorded",
          amount_collected: prevCollected,
          new_balance: curBal,
          allocations: priorRes.rows.map((r) => ({
            order_id: r.order_id,
            allocated_amount: parseFloat(r.amount),
          })),
        });
      }
    }

    // Lock customer balance row
    const balRes = await client.query(
      "SELECT balance FROM customer_balances WHERE restaurant_id = $1 AND customer_id = $2 FOR UPDATE",
      [restaurantId, customerId]
    );
    const currentBalance = balRes.rowCount > 0 ? parseFloat(balRes.rows[0].balance) : 0;

    if (currentBalance <= 0) {
      await client.query("ROLLBACK");
      return res.status(400).json({ success: false, message: "No outstanding balance for this customer" });
    }

    // Allow partial/full collection capped at outstanding balance (Change 9 rule)
    const actualCollect = Math.min(collectAmount, currentBalance);
    let remainingToAllocate = actualCollect;
    const baseKey = safeClientKey || `collect_${customerId}_${restaurantId}_${Date.now()}_${Math.floor(Math.random() * 10000)}`;
    const allocations = [];

    // FIFO across oldest unpaid delivered orders
    const pendingOrdersRes = await client.query(
      `SELECT o.id, o.total_amount, p.payment_method, p.payment_status,
              COALESCE((
                SELECT SUM(l.amount)
                FROM customer_balance_ledger l
                WHERE l.order_id = o.id AND l.entry_type = 'collection_credit'
              ), 0) as already_collected
       FROM orders o
       LEFT JOIN payments p ON p.order_id = o.id
       WHERE o.restaurant_id = $1 AND o.customer_id = $2
         AND o.order_status = 'delivered'
         AND COALESCE(p.payment_status, 'pending') <> 'paid'
       ORDER BY o.delivered_at ASC NULLS FIRST, o.created_at ASC, o.id ASC
       FOR UPDATE OF o`,
      [restaurantId, customerId]
    );

    for (const ord of pendingOrdersRes.rows) {
      if (remainingToAllocate <= 0.009) break;
      const ordTotal = parseFloat(ord.total_amount || 0);
      const ordPaid = parseFloat(ord.already_collected || 0);
      const ordDue = Math.max(0, Math.round((ordTotal - ordPaid) * 100) / 100);
      if (ordDue <= 0) continue;

      const alloc = Math.min(remainingToAllocate, ordDue);
      remainingToAllocate = Math.round((remainingToAllocate - alloc) * 100) / 100;

      await client.query(
        `INSERT INTO customer_balance_ledger
          (restaurant_id, customer_id, entry_type, amount, order_id, note, created_by, idempotency_key)
         VALUES ($1, $2, 'collection_credit', $3, $4, $5, $6, $7)`,
        [
          restaurantId,
          customerId,
          alloc,
          ord.id,
          note && note.trim() ? note.trim() : `Payment collected (${payment_method}) for Order #${ord.id}`,
          req.user.id,
          `${baseKey}_ord_${ord.id}`,
        ]
      );

      const settled = ordPaid + alloc >= ordTotal - 0.009;
      if (settled) {
        await client.query(
          `UPDATE payments
           SET payment_status = 'paid',
               verification_status = CASE WHEN payment_method = 'upi' THEN 'verified' ELSE 'not_required' END,
               verified_by = CASE WHEN payment_method = 'upi' THEN $1 ELSE verified_by END,
               verified_at = CASE WHEN payment_method = 'upi' THEN NOW() ELSE verified_at END,
               updated_at = NOW()
           WHERE order_id = $2`,
          [req.user.id, ord.id]
        );
      }

      allocations.push({
        order_id: ord.id,
        allocated_amount: alloc,
        settled,
      });
    }

    // Any remaining amount not tied to a specific order
    if (remainingToAllocate > 0.009) {
      await client.query(
        `INSERT INTO customer_balance_ledger
          (restaurant_id, customer_id, entry_type, amount, order_id, note, created_by, idempotency_key)
         VALUES ($1, $2, 'collection_credit', $3, NULL, $4, $5, $6)`,
        [
          restaurantId,
          customerId,
          remainingToAllocate,
          note && note.trim() ? note.trim() : `Payment collected (${payment_method})`,
          req.user.id,
          `${baseKey}_unalloc`,
        ]
      );
      allocations.push({
        order_id: null,
        allocated_amount: remainingToAllocate,
        settled: false,
      });
    }

    const newBalance = Math.max(0, Math.round((currentBalance - actualCollect) * 100) / 100);
    await client.query(
      "UPDATE customer_balances SET balance = $1, updated_at = NOW() WHERE restaurant_id = $2 AND customer_id = $3",
      [newBalance, restaurantId, customerId]
    );

    await client.query(
      `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
       VALUES ($1, $2, 'customer_payment_collected', 'user', $3, $4::jsonb)`,
      [
        req.user.id,
        restaurantId,
        customerId,
        JSON.stringify({ amount_collected: actualCollect, payment_method, allocations }),
      ]
    );

    await client.query("COMMIT");
    return res.json({
      success: true,
      message: "Payment collected",
      amount_collected: actualCollect,
      new_balance: newBalance,
      allocations,
    });
  } catch (error) {
    try {
      await client.query("ROLLBACK");
    } catch (_) {}
    console.error("collectCustomerPayment error:", error);
    return res.status(500).json({ success: false, message: "Error recording payment" });
  } finally {
    client.release();
  }
};

// Staff Management
OwnerController.getStaff = async (req, res) => {
  try {
    const result = await db.query(
      `SELECT rs.id, rs.role, rs.is_active, rs.created_at,
              u.id as user_id, u.name, u.phone, u.email, u.email_verified_at, u.avatar_url
       FROM restaurant_staff rs
       JOIN users u ON u.id = rs.user_id
       WHERE rs.restaurant_id = $1
       ORDER BY rs.created_at DESC`,
      [req.restaurant.id]
    );
    return res.json({ success: true, staff: result.rows });
  } catch (error) {
    console.error("getStaff error:", error);
    return res.status(500).json({ success: false, message: "Error fetching staff" });
  }
};

OwnerController.createStaff = async (req, res) => {
  const client = await db.getClient();
  try {
    const { name, phone, email, password, role } = req.body;
    if (!name || !phone || !email || !password || !role) {
      return res.status(400).json({
        success: false,
        message: "Name, phone, email, password, and role are required",
      });
    }
    if (!["rider", "manager"].includes(role)) {
      return res.status(400).json({ success: false, message: "Role must be 'rider' or 'manager'" });
    }
    const normalizedEmail = normalizeEmail(email);
    if (!isValidEmail(normalizedEmail)) {
      return res.status(400).json({ success: false, message: "Please enter a valid email address" });
    }
    if (String(password).length < 6) {
      return res.status(400).json({ success: false, message: "Password must be at least 6 characters" });
    }

    const bcrypt = require("bcrypt");
    const passwordHash = await bcrypt.hash(password, 12);

    await client.query("BEGIN");

    // Check phone uniqueness
    const existing = await client.query("SELECT id FROM users WHERE phone = $1", [phone.trim()]);
    if (existing.rowCount > 0) {
      await client.query("ROLLBACK");
      return res.status(400).json({ success: false, message: "Phone number already registered" });
    }

    // Check email uniqueness (case-insensitive)
    const existingEmail = await client.query(
      "SELECT id FROM users WHERE LOWER(BTRIM(email)) = $1",
      [normalizedEmail]
    );
    if (existingEmail.rowCount > 0) {
      await client.query("ROLLBACK");
      return res.status(409).json({ success: false, message: "Email address already registered" });
    }

    // Create user (auto-verify email on new staff creation)
    const userRes = await client.query(
      `INSERT INTO users (name, phone, email, email_verified_at, password_hash, role, preferred_language)
       VALUES ($1, $2, $3, NOW(), $4, $5, 'en')
       RETURNING id, name, phone, email, email_verified_at, role`,
      [name.trim(), phone.trim(), normalizedEmail, passwordHash, role]
    );
    const user = userRes.rows[0];

    // Create staff record
    const staffRes = await client.query(
      `INSERT INTO restaurant_staff (restaurant_id, user_id, role, created_by)
       VALUES ($1, $2, $3, $4) RETURNING *`,
      [req.restaurant.id, user.id, role, req.user.id]
    );

    await client.query(
      `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
       VALUES ($1, $2, 'owner_staff_created', 'user', $3, $4::jsonb)`,
      [req.user.id, req.restaurant.id, user.id, JSON.stringify({ staff_id: staffRes.rows[0].id, role })]
    );

    await client.query("COMMIT");
    return res.status(201).json({ success: true, staff: { ...user, ...staffRes.rows[0] } });
  } catch (error) {
    try {
      await client.query("ROLLBACK");
    } catch (_) {}
    if (error.code === "23505") {
      return res.status(409).json({ success: false, message: "Phone number or email is already registered" });
    }
    console.error("createStaff error:", error);
    return res.status(500).json({ success: false, message: "Error creating staff account" });
  } finally {
    client.release();
  }
};

OwnerController.updateStaff = async (req, res) => {
  const client = await db.getClient();
  try {
    const { id } = req.params; // staff record id
    const { name, phone, email, role } = req.body;

    await client.query("BEGIN");

    // Verify staff belongs to this restaurant
    const staffRes = await client.query(
      `SELECT rs.*, u.email as current_email
       FROM restaurant_staff rs
       JOIN users u ON u.id = rs.user_id
       WHERE rs.id = $1 AND rs.restaurant_id = $2
       FOR UPDATE OF rs`,
      [id, req.restaurant.id]
    );
    if (staffRes.rowCount === 0) {
      await client.query("ROLLBACK");
      return res.status(404).json({ success: false, message: "Staff not found" });
    }

    const staff = staffRes.rows[0];
    const changedFields = [];

    if (role !== undefined && !["rider", "manager"].includes(role)) {
      await client.query("ROLLBACK");
      return res.status(400).json({ success: false, message: "Role must be 'rider' or 'manager'" });
    }

    const userUpdates = [];
    const userValues = [];
    let uIdx = 1;

    if (name !== undefined) {
      if (!String(name).trim()) {
        await client.query("ROLLBACK");
        return res.status(400).json({ success: false, message: "Staff name cannot be empty" });
      }
      userUpdates.push(`name = $${uIdx++}`);
      userValues.push(String(name).trim());
      changedFields.push("name");
    }

    if (phone !== undefined) {
      const trimmedPhone = String(phone).trim();
      if (!trimmedPhone) {
        await client.query("ROLLBACK");
        return res.status(400).json({ success: false, message: "Staff phone cannot be empty" });
      }
      const dupPhone = await client.query(
        "SELECT id FROM users WHERE phone = $1 AND id <> $2",
        [trimmedPhone, staff.user_id]
      );
      if (dupPhone.rowCount > 0) {
        await client.query("ROLLBACK");
        return res.status(409).json({ success: false, message: "Phone number already in use by another user" });
      }
      userUpdates.push(`phone = $${uIdx++}`);
      userValues.push(trimmedPhone);
      changedFields.push("phone");
    }

    if (email !== undefined) {
      const normalizedEmail = email ? normalizeEmail(email) : null;
      if (normalizedEmail) {
        if (!isValidEmail(normalizedEmail)) {
          await client.query("ROLLBACK");
          return res.status(400).json({ success: false, message: "Please enter a valid email address" });
        }
        const dupEmail = await client.query(
          "SELECT id FROM users WHERE LOWER(BTRIM(email)) = $1 AND id <> $2",
          [normalizedEmail, staff.user_id]
        );
        if (dupEmail.rowCount > 0) {
          await client.query("ROLLBACK");
          return res.status(409).json({ success: false, message: "Email address already in use by another user" });
        }
        if (normalizedEmail !== normalizeEmail(staff.current_email || "")) {
          userUpdates.push(`email = $${uIdx++}`);
          userValues.push(normalizedEmail);
          userUpdates.push(`email_verified_at = NOW()`);
          changedFields.push("email");
        }
      }
    }

    if (role !== undefined && role !== staff.role) {
      userUpdates.push(`role = $${uIdx++}`);
      userValues.push(role);
      await client.query(
        "UPDATE restaurant_staff SET role = $1, updated_at = NOW() WHERE id = $2",
        [role, id]
      );
      changedFields.push("role");
    }

    if (userUpdates.length > 0) {
      userUpdates.push(`updated_at = NOW()`);
      userValues.push(staff.user_id);
      await client.query(
        `UPDATE users SET ${userUpdates.join(", ")} WHERE id = $${uIdx}`,
        userValues
      );
    }

    await client.query(
      `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
       VALUES ($1, $2, 'owner_staff_updated', 'user', $3, $4::jsonb)`,
      [
        req.user.id,
        req.restaurant.id,
        staff.user_id,
        JSON.stringify({ staff_id: staff.id, changed_fields: changedFields }),
      ]
    );

    await client.query("COMMIT");
    return res.json({ success: true, message: "Staff updated" });
  } catch (error) {
    try {
      await client.query("ROLLBACK");
    } catch (_) {}
    if (error.code === "23505") {
      return res.status(409).json({ success: false, message: "Phone number or email is already in use" });
    }
    console.error("updateStaff error:", error);
    return res.status(500).json({ success: false, message: "Error updating staff" });
  } finally {
    client.release();
  }
};

OwnerController.resetStaffPassword = async (req, res) => {
  const staffId = parseInt(req.params.id, 10);
  if (isNaN(staffId) || staffId <= 0) {
    return res.status(400).json({ success: false, message: "Invalid staff ID" });
  }

  const { new_password } = req.body;
  if (!new_password || String(new_password).length < 6) {
    return res.status(400).json({ success: false, message: "New password must be at least 6 characters" });
  }

  const client = await db.getClient();
  try {
    await client.query("BEGIN");

    const staffRes = await client.query(
      "SELECT * FROM restaurant_staff WHERE id = $1 AND restaurant_id = $2",
      [staffId, req.restaurant.id]
    );
    if (staffRes.rowCount === 0) {
      await client.query("ROLLBACK");
      return res.status(404).json({ success: false, message: "Staff not found" });
    }
    const staff = staffRes.rows[0];
    const bcrypt = require("bcrypt");
    const newHash = await bcrypt.hash(String(new_password), 12);

    await client.query(
      `UPDATE users
       SET password_hash = $1,
           token_version = token_version + 1,
           password_reset_otp_hash = NULL,
           password_reset_otp_expires_at = NULL,
           password_reset_otp_attempts = 0,
           updated_at = NOW()
       WHERE id = $2`,
      [newHash, staff.user_id]
    );

    await client.query(
      `INSERT INTO audit_events (actor_user_id, restaurant_id, event_type, entity_type, entity_id, details)
       VALUES ($1, $2, 'owner_reset_staff_password', 'user', $3, $4::jsonb)`,
      [
        req.user.id,
        req.restaurant.id,
        staff.user_id,
        JSON.stringify({ staff_id: staff.id, changed_fields: ["password_hash", "token_version"] }),
      ]
    );

    await client.query("COMMIT");
    return res.json({
      success: true,
      message: "Staff password reset successfully. Active staff sessions have been revoked.",
    });
  } catch (error) {
    try {
      await client.query("ROLLBACK");
    } catch (_) {}
    console.error("resetStaffPassword error:", error);
    return res.status(500).json({ success: false, message: "Error resetting staff password" });
  } finally {
    client.release();
  }
};

OwnerController.deactivateStaff = async (req, res) => {
  try {
    const { id } = req.params;
    const result = await db.query(
      "UPDATE restaurant_staff SET is_active = FALSE, updated_at = NOW() WHERE id = $1 AND restaurant_id = $2 RETURNING user_id",
      [id, req.restaurant.id]
    );
    if (result.rowCount === 0) return res.status(404).json({ success: false, message: "Staff not found" });
    await db.query(
      "UPDATE users SET is_active = FALSE, token_version = token_version + 1, updated_at = NOW() WHERE id = $1",
      [result.rows[0].user_id]
    );
    return res.json({ success: true, message: "Staff deactivated" });
  } catch (error) {
    console.error("deactivateStaff error:", error);
    return res.status(500).json({ success: false, message: "Error deactivating staff" });
  }
};

OwnerController.activateStaff = async (req, res) => {
  try {
    const { id } = req.params;
    const result = await db.query(
      "UPDATE restaurant_staff SET is_active = TRUE, updated_at = NOW() WHERE id = $1 AND restaurant_id = $2 RETURNING user_id",
      [id, req.restaurant.id]
    );
    if (result.rowCount === 0) return res.status(404).json({ success: false, message: "Staff not found" });
    await db.query("UPDATE users SET is_active = TRUE WHERE id = $1", [result.rows[0].user_id]);
    return res.json({ success: true, message: "Staff activated" });
  } catch (error) {
    console.error("activateStaff error:", error);
    return res.status(500).json({ success: false, message: "Error activating staff" });
  }
};

module.exports = OwnerController;
