const path = require("path");
const db = require("../config/db");
const bcrypt = require("bcrypt");
require("dotenv").config({ path: path.join(__dirname, "../.env") });

async function cleanDatabase() {
  const client = await db.getClient();
  try {
    console.log("Starting full database cleanup...");
    await client.query("BEGIN");

    // 1. Truncate all business/order/content tables in reverse dependency order
    await client.query(`
      TRUNCATE TABLE 
        customer_balance_ledger,
        customer_balances,
        restaurant_staff,
        addon_categories,
        order_item_price_adjustments,
        order_item_components,
        order_items,
        payments,
        notifications,
        user_device_tokens,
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
        restaurants
      RESTART IDENTITY CASCADE;
    `);

    // 2. Remove all non-admin users
    await client.query("DELETE FROM users WHERE role != 'admin'");

    // 3. Ensure Platform Admin account is cleanly set up
    const adminPassword = process.env.ADMIN_PASSWORD || "De@dp00l";
    const saltRounds = 10;
    const adminHash = await bcrypt.hash(adminPassword, saltRounds);

    const adminCheck = await client.query("SELECT id FROM users WHERE role = 'admin' LIMIT 1");
    if (adminCheck.rowCount === 0) {
      await client.query(
        `INSERT INTO users (name, phone, email, password_hash, role, preferred_language)
         OVERRIDING SYSTEM VALUE
         VALUES (1, 'Platform Admin', '8153841193', 'admin@dreamthali.com', $1, 'admin', 'en')`,
        [adminHash]
      );
    } else {
      await client.query(
        `UPDATE users 
         SET password_hash = $1, email = 'admin@dreamthali.com', name = 'Platform Admin', updated_at = NOW()
         WHERE role = 'admin'`,
        [adminHash]
      );
    }

    // Reset users identity sequence so subsequent users start from 2
    await client.query("ALTER TABLE users ALTER COLUMN id RESTART WITH 2");

    await client.query("COMMIT");
    console.log("✓ Database successfully cleaned!");
    console.log("  All test data removed across all tables.");
    console.log("  Only Platform Admin user remains with fresh identity sequence.");

    // Verification
    const res = await client.query(
      "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name"
    );
    console.log("\nPost-cleanup table status:");
    for (const row of res.rows) {
      const t = row.table_name;
      const cnt = (await client.query(`SELECT COUNT(*) FROM "${t}"`)).rows[0].count;
      console.log(`  ${t}: ${cnt}`);
    }

    const adminUser = await client.query("SELECT id, name, phone, email, role FROM users");
    console.log("\nRemaining users:", adminUser.rows);
  } catch (err) {
    await client.query("ROLLBACK");
    console.error("Cleanup failed:", err);
    process.exit(1);
  } finally {
    client.release();
    process.exit(0);
  }
}

cleanDatabase();
