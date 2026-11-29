const path = require("path");
const { Pool } = require("pg");
const bcrypt = require("bcrypt");
require("dotenv").config({ path: path.join(__dirname, "../.env") });

const pool = new Pool({
  host: process.env.DB_HOST || "127.0.0.1",
  port: parseInt(process.env.DB_PORT || "5432", 10),
  user: process.env.DB_USER || "postgres",
  password: process.env.DB_PASSWORD || "999999",
  database: process.env.DB_NAME || "tiffin_db",
});

async function seed() {
  const client = await pool.connect();
  try {
    console.log("Seeding initial development data...");
    await client.query("BEGIN");

    // Clean existing data for clean re-seeding if needed
    // (Truncate in reverse dependency order)
    await client.query(`
      TRUNCATE TABLE 
        order_item_price_adjustments,
        order_item_components,
        order_items,
        payments,
        notifications,
        audit_events,
        orders,
        daily_menu_modification_rules,
        daily_menu_item_components,
        daily_menu_items,
        daily_menus,
        thali_modification_rules,
        thali_template_components,
        thali_templates,
        content_translations,
        food_items,
        food_categories,
        customer_addresses,
        customer_profiles,
        restaurants,
        users
      RESTART IDENTITY CASCADE;
    `);

    // 1. Users
    const saltRounds = 10;
    // Development administrator credentials (Feature 4 of Change 3)
    const isProd = process.env.NODE_ENV === "production";
    const adminPhone = isProd ? (process.env.ADMIN_PHONE || "8320689607") : "8320689607";
    const adminPassword = isProd ? (process.env.ADMIN_PASSWORD || null) : "De@dp00l";
    if (isProd && !adminPassword) {
      throw new Error("ADMIN_PASSWORD must be set in production environment");
    }
    const adminHash = await bcrypt.hash(adminPassword, saltRounds);
    const ownerHash = await bcrypt.hash("ownerpassword", saltRounds);
    const customerHash = await bcrypt.hash("customerpassword", saltRounds);

    const adminUser = (
      await client.query(
        `INSERT INTO users (name, phone, email, password_hash, role, preferred_language)
         VALUES ($1, $2, $3, $4, $5, $6)
         ON CONFLICT (phone) DO UPDATE SET 
           password_hash = EXCLUDED.password_hash,
           name = EXCLUDED.name,
           email = EXCLUDED.email,
           role = 'admin',
           updated_at = NOW()
         RETURNING id`,
        ["Platform Admin", adminPhone, "admin@tiffin.local", adminHash, "admin", "en"]
      )
    ).rows[0];

    const ownerUser = (
      await client.query(
        `INSERT INTO users (name, phone, email, password_hash, role, preferred_language)
         VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
        ["Rameshbhai Patel", "9876543211", "ramesh@annapurna.local", ownerHash, "owner", "gu"]
      )
    ).rows[0];

    const customerUser = (
      await client.query(
        `INSERT INTO users (name, phone, email, password_hash, role, preferred_language)
         VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
        ["Pooja Sharma", "9876543212", "pooja@example.local", customerHash, "customer", "en"]
      )
    ).rows[0];

    // 2. Restaurant
    const restaurant = (
      await client.query(
        `INSERT INTO restaurants 
          (owner_id, name, address, contact_phone, approval_status, upi_id, upi_account_type, upi_verification_status, upi_verified_at, approved_at)
         VALUES ($1, $2, $3, $4, 'approved', 'annapurna@upi', 'merchant', 'verified', NOW(), NOW())
         RETURNING id`,
        [ownerUser.id, "Annapurna Tiffin Service", "101, Swastik Cross Rd, Navrangpura, Ahmedabad", "9876543211"]
      )
    ).rows[0];

    // 3. Customer Profile & Address
    await client.query(
      `INSERT INTO customer_profiles (user_id, restaurant_id)
       VALUES ($1, $2)`,
      [customerUser.id, restaurant.id]
    );

    await client.query(
      `INSERT INTO customer_addresses 
        (customer_id, label, recipient_name, phone, address_line, landmark, latitude, longitude, is_default)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, TRUE)`,
      [
        customerUser.id,
        "Home",
        "Pooja Sharma",
        "9876543212",
        "Flat 304, Shivalik Heights, Anandnagar Road, Prahladnagar, Ahmedabad",
        "Opposite Titanium City Center",
        23.012500,
        72.515200,
      ]
    );

    // 4. Categories
    const catRoti = (
      await client.query(
        `INSERT INTO food_categories (restaurant_id, name_en) VALUES ($1, 'Roti & Bread') RETURNING id`,
        [restaurant.id]
      )
    ).rows[0];

    const catSabzi = (
      await client.query(
        `INSERT INTO food_categories (restaurant_id, name_en) VALUES ($1, 'Sabzi') RETURNING id`,
        [restaurant.id]
      )
    ).rows[0];

    const catDal = (
      await client.query(
        `INSERT INTO food_categories (restaurant_id, name_en) VALUES ($1, 'Dal & Kadhi') RETURNING id`,
        [restaurant.id]
      )
    ).rows[0];

    const catRice = (
      await client.query(
        `INSERT INTO food_categories (restaurant_id, name_en) VALUES ($1, 'Rice') RETURNING id`,
        [restaurant.id]
      )
    ).rows[0];

    const catBeverages = (
      await client.query(
        `INSERT INTO food_categories (restaurant_id, name_en) VALUES ($1, 'Beverages & Extras') RETURNING id`,
        [restaurant.id]
      )
    ).rows[0];

    // 5. Food Items & Catalogue Add-ons
    const itemChaas = (
      await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, name_en, description_en, price, is_visible, is_available)
         VALUES ($1, $2, 'Masala Chaas (Buttermilk)', 'Chilled fresh spiced buttermilk with roasted cumin', 15.00, TRUE, TRUE)
         RETURNING id`,
        [restaurant.id, catBeverages.id]
      )
    ).rows[0];

    const itemExtraRoti = (
      await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, name_en, description_en, price, is_visible, is_available)
         VALUES ($1, $2, 'Extra Ghee Phulka Roti', 'Fresh hot whole wheat roti with pure ghee', 10.00, TRUE, TRUE)
         RETURNING id`,
        [restaurant.id, catRoti.id]
      )
    ).rows[0];

    const itemGulabJamun = (
      await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, name_en, description_en, price, is_visible, is_available)
         VALUES ($1, $2, 'Gulab Jamun (2 pcs)', 'Warm soft khoya dumplings soaked in rose syrup', 30.00, TRUE, TRUE)
         RETURNING id`,
        [restaurant.id, catBeverages.id]
      )
    ).rows[0];

    // Food item components
    const itemSevTameta = (
      await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, name_en, description_en, price, is_visible, is_available)
         VALUES ($1, $2, 'Sev Tameta Nu Shaak', 'Tangy spicy tomato gravy topped with crispy ratlami sev', 0.00, FALSE, TRUE)
         RETURNING id`,
        [restaurant.id, catSabzi.id]
      )
    ).rows[0];

    const itemBhindi = (
      await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, name_en, description_en, price, is_visible, is_available)
         VALUES ($1, $2, 'Bhindi Sambhariya', 'Stuffed okra cooked with aromatic spices and coconut', 0.00, FALSE, TRUE)
         RETURNING id`,
        [restaurant.id, catSabzi.id]
      )
    ).rows[0];

    const itemDal = (
      await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, name_en, description_en, price, is_visible, is_available)
         VALUES ($1, $2, 'Khatti Meethi Gujarati Dal', 'Traditional sweet and sour toor dal with peanuts', 0.00, FALSE, TRUE)
         RETURNING id`,
        [restaurant.id, catDal.id]
      )
    ).rows[0];

    const itemRice = (
      await client.query(
        `INSERT INTO food_items (restaurant_id, category_id, name_en, description_en, price, is_visible, is_available)
         VALUES ($1, $2, 'Steamed Jeera Rice', 'Fragrant long grain rice tempered with cumin seeds', 0.00, FALSE, TRUE)
         RETURNING id`,
        [restaurant.id, catRice.id]
      )
    ).rows[0];

    // Insert Translations for items
    await client.query(
      `INSERT INTO content_translations (content_type, content_id, language_code, translated_name, translated_description, translation_source, is_reviewed)
       VALUES 
       ('food_item', $1, 'hi', 'मसाला छाछ', 'भुने हुए जीरे के साथ ताज़ी ठंडी छाछ', 'manual', TRUE),
       ('food_item', $1, 'gu', 'મસાલા છાશ', 'જીરું અને મસાલા સાથેની તાજી ઠંડી છાશ', 'manual', TRUE),
       ('food_item', $2, 'hi', 'अतिरिक्त घी फुल्का रोटी', 'शुद्ध घी वाली ताज़ी गरमागरम रोटी', 'manual', TRUE),
       ('food_item', $2, 'gu', 'વધારાની ઘી વાળી ફુલકા રોટલી', 'શુદ્ધ ઘી સાથેની ગરમાગરમ ઘઉંની રોટલી', 'manual', TRUE),
       ('food_item', $3, 'hi', 'गुलाब जामुन (2 नग)', 'गुलाब की चाशनी में डूबे मीठे गुलाब जामुन', 'manual', TRUE),
       ('food_item', $3, 'gu', 'ગુલાબ જાંબુ (2 નંગ)', 'ગુલાબની ચાસણીમાં પલાળેલા નરમ ગુલાબ જાંબુ', 'manual', TRUE)`,
      [itemChaas.id, itemExtraRoti.id, itemGulabJamun.id]
    );

    // 6. Thali Template
    const template = (
      await client.query(
        `INSERT INTO thali_templates (restaurant_id, name_en, standard_price, is_active)
         VALUES ($1, 'Special Kathiyawadi Thali', 130.00, TRUE)
         RETURNING id`,
        [restaurant.id]
      )
    ).rows[0];

    // Template components
    const compRoti = (
      await client.query(
        `INSERT INTO thali_template_components 
          (thali_template_id, category_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Phulka Roti', 1, 4, TRUE, TRUE, 1) RETURNING id`,
        [template.id, catRoti.id]
      )
    ).rows[0];

    const compSabzi1 = (
      await client.query(
        `INSERT INTO thali_template_components 
          (thali_template_id, category_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Dry Sabzi', 2, 1, TRUE, TRUE, 2) RETURNING id`,
        [template.id, catSabzi.id]
      )
    ).rows[0];

    const compSabzi2 = (
      await client.query(
        `INSERT INTO thali_template_components 
          (thali_template_id, category_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Gravy Sabzi', 3, 1, TRUE, TRUE, 3) RETURNING id`,
        [template.id, catSabzi.id]
      )
    ).rows[0];

    const compDal = (
      await client.query(
        `INSERT INTO thali_template_components 
          (thali_template_id, category_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Dal / Kadhi', 4, 1, TRUE, FALSE, 4) RETURNING id`,
        [template.id, catDal.id]
      )
    ).rows[0];

    const compRice = (
      await client.query(
        `INSERT INTO thali_template_components 
          (thali_template_id, category_id, component_label_en, slot_number, default_quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Rice', 5, 1, TRUE, TRUE, 5) RETURNING id`,
        [template.id, catRice.id]
      )
    ).rows[0];

    // Modification rules (e.g. reduce roti price discount)
    await client.query(
      `INSERT INTO thali_modification_rules 
        (component_id, modification_type, price_adjustment, adjustment_basis, is_allowed)
       VALUES 
        ($1, 'reduce_quantity', -5.00, 'per_unit', TRUE),
        ($2, 'remove', -15.00, 'fixed', TRUE)`,
      [compRoti.id, compRice.id]
    );

    // 7. Today's Published Daily Menu
    const dailyMenu = (
      await client.query(
        `INSERT INTO daily_menus (restaurant_id, menu_date, status, published_at)
         VALUES ($1, CURRENT_DATE, 'published', NOW())
         RETURNING id`,
        [restaurant.id]
      )
    ).rows[0];

    const dailyMenuItem = (
      await client.query(
        `INSERT INTO daily_menu_items 
          (daily_menu_id, thali_template_id, name_en_snapshot, price, is_available, display_order)
         VALUES ($1, $2, 'Special Kathiyawadi Thali (Today Special)', 130.00, TRUE, 1)
         RETURNING id`,
        [dailyMenu.id, template.id]
      )
    ).rows[0];

    // Add components for today's thali
    const dCompRoti = (
      await client.query(
        `INSERT INTO daily_menu_item_components 
          (daily_menu_item_id, food_item_id, component_name_snapshot, slot_number, quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, '4 Ghee Phulka Rotis', 1, 4, TRUE, TRUE, 1) RETURNING id`,
        [dailyMenuItem.id, itemExtraRoti.id]
      )
    ).rows[0];

    const dCompBhindi = (
      await client.query(
        `INSERT INTO daily_menu_item_components 
          (daily_menu_item_id, food_item_id, component_name_snapshot, slot_number, quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Bhindi Sambhariya', 2, 1, TRUE, TRUE, 2) RETURNING id`,
        [dailyMenuItem.id, itemBhindi.id]
      )
    ).rows[0];

    const dCompSev = (
      await client.query(
        `INSERT INTO daily_menu_item_components 
          (daily_menu_item_id, food_item_id, component_name_snapshot, slot_number, quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Sev Tameta Nu Shaak', 3, 1, TRUE, TRUE, 3) RETURNING id`,
        [dailyMenuItem.id, itemSevTameta.id]
      )
    ).rows[0];

    const dCompDal = (
      await client.query(
        `INSERT INTO daily_menu_item_components 
          (daily_menu_item_id, food_item_id, component_name_snapshot, slot_number, quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Gujarati Khatti Meethi Dal', 4, 1, TRUE, FALSE, 4) RETURNING id`,
        [dailyMenuItem.id, itemDal.id]
      )
    ).rows[0];

    const dCompRice = (
      await client.query(
        `INSERT INTO daily_menu_item_components 
          (daily_menu_item_id, food_item_id, component_name_snapshot, slot_number, quantity, is_required, is_modifiable, display_order)
         VALUES ($1, $2, 'Jeera Rice', 5, 1, TRUE, TRUE, 5) RETURNING id`,
        [dailyMenuItem.id, itemRice.id]
      )
    ).rows[0];

    // Daily menu modification rules
    await client.query(
      `INSERT INTO daily_menu_modification_rules 
        (daily_menu_item_id, component_id, modification_type, price_adjustment, adjustment_basis, is_allowed)
       VALUES 
        ($1, $2, 'reduce_quantity', -5.00, 'per_unit', TRUE),
        ($1, $3, 'remove', -15.00, 'fixed', TRUE)`,
      [dailyMenuItem.id, dCompRoti.id, dCompRice.id]
    );

    await client.query("COMMIT");
    console.log("✓ Seed completed successfully!");
    console.log("-----------------------------------------");
    console.log(`Admin:    phone: ${adminPhone} (role: admin)`);
    console.log("Owner:    phone: 9876543211 (role: owner)");
    console.log("Customer: phone: 9876543212 (role: customer)");
    console.log("-----------------------------------------");
  } catch (err) {
    await client.query("ROLLBACK");
    console.error("Seeding failed:", err);
    throw err;
  } finally {
    client.release();
    await pool.end();
  }
}

seed();
