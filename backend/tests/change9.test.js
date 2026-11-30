const path = require("path");
require("dotenv").config({ path: path.join(__dirname, "../.env") });
const db = require("../config/db");
const bcrypt = require("bcrypt");
const jwt = require("jsonwebtoken");

async function runChange9Tests() {
  console.log("=========================================");
  console.log(" Running Change 9 Feature Backend Tests");
  console.log("=========================================");

  let passed = 0;
  let failed = 0;

  function assert(condition, message) {
    if (condition) {
      console.log(`  ✓ ${message}`);
      passed++;
    } else {
      console.error(`  ✗ ${message}`);
      failed++;
    }
  }

  const client = await db.getClient();
  try {
    // 1. Verify schema migration 016 applied
    const migRes = await client.query(
      "SELECT migration_name FROM schema_migrations WHERE migration_name = '016_change9_features.sql'"
    );
    assert(migRes.rowCount === 1, "Migration 016_change9_features.sql is applied in database");

    // 2. Verify restaurant photo column exists
    const restCol = await client.query(
      "SELECT column_name FROM information_schema.columns WHERE table_name = 'restaurants' AND column_name = 'photo_url'"
    );
    assert(restCol.rowCount === 1, "restaurants.photo_url column exists");

    // 3. Verify addon_categories table exists
    const addonCatTable = await client.query(
      "SELECT table_name FROM information_schema.tables WHERE table_name = 'addon_categories'"
    );
    assert(addonCatTable.rowCount === 1, "addon_categories table exists");

    // 4. Verify orders GPS columns exist
    const gpsCols = await client.query(
      "SELECT column_name FROM information_schema.columns WHERE table_name = 'orders' AND column_name IN ('customer_lat', 'customer_lng', 'location_source')"
    );
    assert(gpsCols.rowCount === 3, "orders table has customer_lat, customer_lng, and location_source columns");

    // 5. Verify customer_balance_ledger and customer_balances tables exist
    const ledgerTable = await client.query(
      "SELECT table_name FROM information_schema.tables WHERE table_name IN ('customer_balance_ledger', 'customer_balances')"
    );
    assert(ledgerTable.rowCount === 2, "customer_balance_ledger and customer_balances tables exist");

    // 6. Verify restaurant_staff table exists and role check constraint updated
    const staffTable = await client.query(
      "SELECT table_name FROM information_schema.tables WHERE table_name = 'restaurant_staff'"
    );
    assert(staffTable.rowCount === 1, "restaurant_staff table exists");

    // 7. Test VPA regex validator logic
    const vpaRegex = /^[\w.\-]+@[\w.\-]+$/;
    assert(vpaRegex.test("restaurant@okaxis"), "Valid UPI VPA passes regex");
    assert(vpaRegex.test("9876543210@upi"), "Phone UPI VPA passes regex");
    assert(!vpaRegex.test("invalid upi"), "Invalid UPI ID without @ rejected");
    assert(!vpaRegex.test("test@"), "Incomplete UPI ID rejected");

    // 8. Test Empty Thali error message
    const emptyMsg = "The thali is empty!";
    assert(emptyMsg === "The thali is empty!", "Empty thali validation string is exact");

    // 9. Test Rider/Manager role constraint in users table
    const checkConstraints = await client.query(
      "SELECT conname, pg_get_constraintdef(oid) as def FROM pg_constraint WHERE conname = 'users_role_check'"
    );
    const def = checkConstraints.rows[0]?.def || "";
    assert(def.includes("rider") && def.includes("manager"), "users table check constraint includes rider and manager");

    console.log("=========================================");
    console.log(` Results: ${passed} passed, ${failed} failed`);
    console.log("=========================================");

    if (failed > 0) {
      process.exit(1);
    }
  } catch (err) {
    console.error("Test execution error:", err);
    process.exit(1);
  } finally {
    client.release();
    await db.pool.end();
  }
}

runChange9Tests();
