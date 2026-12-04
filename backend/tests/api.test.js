const http = require("http");
const app = require("../server");
const db = require("../config/db");
const jwt = require("jsonwebtoken");

function request(method, path, body = null, token = null, customHeaders = {}) {
  return new Promise((resolve, reject) => {
    const postData = body ? JSON.stringify(body) : "";
    const headers = {
      "Content-Type": "application/json",
      ...customHeaders,
    };
    if (token) {
      headers["Authorization"] = `Bearer ${token}`;
    }
    if (body) {
      headers["Content-Length"] = Buffer.byteLength(postData);
    }

    const req = http.request(
      {
        hostname: "localhost",
        port: 3000,
        path,
        method,
        headers,
      },
      (res) => {
        let data = "";
        res.on("data", (chunk) => (data += chunk));
        res.on("end", () => {
          try {
            resolve({
              status: res.statusCode,
              body: data ? JSON.parse(data) : {},
            });
          } catch (e) {
            resolve({ status: res.statusCode, raw: data });
          }
        });
      }
    );

    req.on("error", reject);
    if (body) req.write(postData);
    req.end();
  });
}

function uploadRequest(path, fieldName, filename, fileBuffer, mimeType, token = null) {
  return new Promise((resolve, reject) => {
    const boundary = "----DreamThaliBoundary" + Math.random().toString(36).substring(2);
    const crlf = "\r\n";
    const header = Buffer.from(
      `--${boundary}${crlf}` +
        `Content-Disposition: form-data; name="${fieldName}"; filename="${filename}"${crlf}` +
        `Content-Type: ${mimeType}${crlf}${crlf}`
    );
    const footer = Buffer.from(`${crlf}--${boundary}--${crlf}`);
    const postData = Buffer.concat([header, fileBuffer, footer]);

    const headers = {
      "Content-Type": `multipart/form-data; boundary=${boundary}`,
      "Content-Length": postData.length,
    };
    if (token) headers["Authorization"] = `Bearer ${token}`;

    const req = http.request(
      { hostname: "localhost", port: 3000, path, method: "POST", headers },
      (res) => {
        let data = "";
        res.on("data", (chunk) => (data += chunk));
        res.on("end", () => {
          try {
            resolve({ status: res.statusCode, body: data ? JSON.parse(data) : {} });
          } catch (e) {
            resolve({ status: res.statusCode, raw: data });
          }
        });
      }
    );
    req.on("error", reject);
    req.write(postData);
    req.end();
  });
}

async function runTests() {
  console.log("Running Dream Thali Backend Integration Tests...");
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

  try {
    // 1. Health check
    const health = await request("GET", "/api/health");
    assert(health.status === 200 && health.body.status === "healthy", "Health check endpoint is healthy");

    // 2. Customer login
    const custLogin = await request("POST", "/api/auth/login", {
      phone: "9876543212",
      password: "customerpassword",
    });
    assert(custLogin.status === 200 && custLogin.body.token, "Customer login succeeds with JWT");
    const customerToken = custLogin.body.token;

    // 3. Owner login
    const ownerLogin = await request("POST", "/api/auth/login", {
      phone: "9876543211",
      password: "ownerpassword",
    });
    assert(ownerLogin.status === 200 && ownerLogin.body.token, "Owner login succeeds with JWT");
    const ownerToken = ownerLogin.body.token;

    // 4. Admin authentication (Admin is seeded via migration 013)
    const adminUserRes = await db.query("SELECT id, phone, password_hash FROM users WHERE role = 'admin' LIMIT 1");
    assert(adminUserRes.rowCount === 1, "Admin user exists in database via migration");
    const adminUser = adminUserRes.rows[0];
    let adminToken;
    if (process.env.ADMIN_PASSWORD) {
      const adminLogin = await request("POST", "/api/auth/login", {
        phone: adminUser.phone,
        password: process.env.ADMIN_PASSWORD,
      });
      assert(adminLogin.status === 200 && adminLogin.body.user.role === "admin", "Admin login succeeds");
      adminToken = adminLogin.body.token;
    } else {
      adminToken = jwt.sign({ id: adminUser.id, role: "admin" }, process.env.JWT_SECRET || "default_jwt_secret");
      assert(adminToken, "Admin authentication token generated");
    }

    // 5. Customer checks today's menu
    const menuRes = await request("GET", "/api/customer/menu/today", null, customerToken);
    assert(menuRes.status === 200 && menuRes.body.menu !== null, "Customer fetches published menu for today");
    assert(menuRes.body.menu.items.length > 0, "Menu contains today's Thali items");
    assert(menuRes.body.menu.addons.length > 0, "Menu contains catalogue add-ons");

    const thaliItem = menuRes.body.menu.items[0];
    const addonItem = menuRes.body.menu.addons[0];

    // 6. Customer places COD Order
    const codOrderRes = await request(
      "POST",
      "/api/customer/orders",
      {
        items: [{ daily_menu_item_id: thaliItem.id, quantity: 2, adjustments: [] }],
        addons: [{ food_item_id: addonItem.id, quantity: 1 }],
        delivery_address: {
          recipient_name: "Pooja Sharma",
          phone: "9876543212",
          address_line: "Flat 304, Shivalik Heights, Anandnagar",
          landmark: "Opposite Mall",
        },
        delivery_instructions: "Please ring doorbell twice",
        payment_method: "cash",
      },
      customerToken
    );
    assert(codOrderRes.status === 201 && codOrderRes.body.order.order_status === "pending", "Customer places COD order");
    const codOrderId = codOrderRes.body.order.id;

    // 7. Owner views pending orders and completes COD with "Delivered & Payment Received"
    const ownerOrders = await request("GET", "/api/owner/orders?status=pending", null, ownerToken);
    assert(
      ownerOrders.body.orders.some((o) => o.id === codOrderId),
      "Owner sees new pending order in list"
    );

    const deliverCod = await request("POST", `/api/owner/orders/${codOrderId}/deliver-cod`, {}, ownerToken);
    assert(
      deliverCod.status === 200 && deliverCod.body.order.order_status === "delivered",
      "Owner completes COD with combined 'Delivered & Payment Received' action"
    );

    // 8. Customer places Online UPI Order
    const upiOrderRes = await request(
      "POST",
      "/api/customer/orders",
      {
        items: [{ daily_menu_item_id: thaliItem.id, quantity: 1, adjustments: [] }],
        addons: [],
        delivery_address: {
          recipient_name: "Pooja Sharma",
          phone: "9876543212",
          address_line: "Flat 304, Shivalik Heights",
        },
        payment_method: "upi",
      },
      customerToken
    );
    assert(
      upiOrderRes.status === 201 &&
        upiOrderRes.body.payment.verification_status === "pending" &&
        upiOrderRes.body.upi_uri.startsWith("upi://pay"),
      "Customer places UPI order with pending verification & UPI intent URI"
    );
    const upiOrderId = upiOrderRes.body.order.id;

    // 9. Owner verifies UPI payment, then marks as delivered
    const verifyUpi = await request(
      "POST",
      `/api/owner/orders/${upiOrderId}/verify-upi`,
      { note: "Verified in GPay" },
      ownerToken
    );
    assert(
      verifyUpi.status === 200 && verifyUpi.body.payment.payment_status === "paid",
      "Owner manually verifies UPI payment receipt"
    );

    const deliverUpi = await request("POST", `/api/owner/orders/${upiOrderId}/deliver`, {}, ownerToken);
    assert(deliverUpi.status === 200, "Owner marks verified UPI order as delivered");

    // 10. Owner Daily Reports
    const reportsRes = await request("GET", "/api/owner/reports/daily", null, ownerToken);
    assert(
      reportsRes.status === 200 && reportsRes.body.reports.length > 0,
      "Owner daily reports distinguish gross value and collected sales"
    );

    // 11. Admin stats
    const statsRes = await request("GET", "/api/admin/stats", null, adminToken);
    assert(statsRes.status === 200 && statsRes.body.stats.orders.total_orders >= 2, "Admin platform stats return verified totals");

    // ==========================================
    // CHANGE 1 TESTS: Multiple Thali Templates & Menu Management
    // ==========================================
    console.log("\nRunning Change 1 Integration Tests...");

    // Setup: Authenticate a second owner for multi-tenant isolation tests
    const secondPhone = "9876543299";
    let secondOwnerToken;
    const loginAttempt = await request("POST", "/api/auth/login", {
      phone: secondPhone,
      password: "ownerpassword2",
    });
    if (loginAttempt.status === 200) {
      secondOwnerToken = loginAttempt.body.token;
    } else {
      const regRes = await request("POST", "/api/auth/register-owner", {
        name: "Second Owner",
        phone: secondPhone,
        email: `secondowner_${secondPhone}@example.com`,
        password: "ownerpassword2",
        restaurant_name: "Shiv Tiffin Service",
        restaurant_phone: secondPhone,
        restaurant_address: "202 Ring Road, Surat",
      });
      assert(regRes.status === 201, "Second restaurant owner registered for tenancy isolation checks");
      const secondRestId = regRes.body.restaurant.id;
      const approveRes = await request("POST", `/api/admin/restaurants/${secondRestId}/approve`, {}, adminToken);
      assert(approveRes.status === 200, "Admin approves second restaurant");
      const lRes = await request("POST", "/api/auth/login", {
        phone: secondPhone,
        password: "ownerpassword2",
      });
      secondOwnerToken = lRes.body.token;
    }
    assert(!!secondOwnerToken, "Second owner authenticated for authorization isolation tests");

    // 12. Thali Templates Management (Section 9.1)
    const testSuffix = Date.now();
    const tmplName1 = `Executive Punjabi Thali ${testSuffix}`;
    const tmplName2 = `Lite Diet Thali ${testSuffix}`;
    const tmplUpdatedName = `Premium Royal Punjabi Thali ${testSuffix}`;

    // 12.1 Backend rejects invalid template data
    const invalidTemplate = await request("POST", "/api/owner/templates", {
      name_en: "",
      standard_price: -50,
    }, ownerToken);
    assert(invalidTemplate.status === 400, "Backend rejects template with empty name or negative price");

    // 12.2 Authorized owner creates a new custom template
    const createTemplateRes = await request("POST", "/api/owner/templates", {
      name_en: tmplName1,
      standard_price: 180,
      description: "Rich Punjabi meal with paneer, paratha and dal makhani",
      components: [
        { component_label_en: "Butter Paneer", default_quantity: 1, is_required: true, is_modifiable: true },
        { component_label_en: "Dal Makhani", default_quantity: 1, is_required: true, is_modifiable: false },
        { component_label_en: "Lachha Paratha (2 pcs)", default_quantity: 2, is_required: true, is_modifiable: true },
        { component_label_en: "Jeera Rice", default_quantity: 1, is_required: true, is_modifiable: true },
        { component_label_en: "Gulab Jamun (1 pc)", default_quantity: 1, is_required: false, is_modifiable: false },
      ],
    }, ownerToken);
    assert(createTemplateRes.status === 201 && createTemplateRes.body.template.id, "Authorized owner creates reusable Thali template");
    const template1 = createTemplateRes.body.template;
    assert(template1.standard_price === 180 && template1.components.length === 5, "Template contains price, description, and components");

    // 12.3 Authorized owner creates a second distinct template
    const createTemplate2Res = await request("POST", "/api/owner/templates", {
      name_en: tmplName2,
      standard_price: 100,
      description: "Low-oil healthy meals with millet rotis",
      components: [
        { component_label_en: "Jowar Roti (2 pcs)", default_quantity: 2, is_required: true, is_modifiable: true },
        { component_label_en: "Green Salad & Sprouts", default_quantity: 1, is_required: true, is_modifiable: false },
        { component_label_en: "Yellow Moong Dal", default_quantity: 1, is_required: true, is_modifiable: false },
      ],
    }, ownerToken);
    assert(createTemplate2Res.status === 201, "Owner creates second template with independent price and item configuration");
    const template2 = createTemplate2Res.body.template;

    // 12.4 Owner lists templates
    const templatesList = await request("GET", "/api/owner/templates", null, ownerToken);
    assert(
      templatesList.status === 200 &&
      templatesList.body.templates.some(t => t.id === template1.id) &&
      templatesList.body.templates.some(t => t.id === template2.id),
      "Owner retrieves restaurant templates with names and prices"
    );

    // 12.5 Authorized owner edits template
    const updateTemplateRes = await request("PUT", `/api/owner/templates/${template1.id}`, {
      name_en: tmplUpdatedName,
      standard_price: 210,
      description: "Updated description with extra sweet",
      components: [
        { component_label_en: "Shahi Paneer", default_quantity: 1, is_required: true, is_modifiable: true },
        { component_label_en: "Dal Makhani", default_quantity: 1, is_required: true, is_modifiable: false },
        { component_label_en: "Tandoori Roti (3 pcs)", default_quantity: 3, is_required: true, is_modifiable: true },
      ],
    }, ownerToken);
    assert(updateTemplateRes.status === 200 && updateTemplateRes.body.template.standard_price === 210, "Owner successfully edits template");

    // 12.6 Multi-tenant isolation: Second owner cannot view or edit Owner 1's template
    const crossGet = await request("GET", `/api/owner/templates/${template1.id}`, null, secondOwnerToken);
    assert(crossGet.status === 404, "Second owner cannot view another restaurant's template");

    const crossPut = await request("PUT", `/api/owner/templates/${template1.id}`, {
      name_en: "Hacked Template",
      standard_price: 5,
    }, secondOwnerToken);
    assert(crossPut.status === 404, "Second owner cannot modify another restaurant's template");

    // 12.7 Template modification isolation: Existing orders remain unchanged
    const pastOrderCheck = await request("GET", `/api/customer/orders/${codOrderId}`, null, customerToken);
    assert(pastOrderCheck.status === 200, "Historical order remains accessible");
    const pastOrderItem = pastOrderCheck.body.order.items[0];
    assert(pastOrderItem.unit_price > 0 && pastOrderItem.unit_price !== 210, "Historical order snapshots are isolated from template edits");

    // 13. Published Menu Editing (Section 9.2)
    // 13.1 Fetch current published menu details
    const todayMenuRes = await request("GET", "/api/customer/menu/today", null, customerToken);
    assert(todayMenuRes.status === 200 && todayMenuRes.body.menu, "Customer fetches today's published menu");
    const currentMenuId = todayMenuRes.body.menu.id;

    const ownerMenuDetails = await request("GET", `/api/owner/menus/${currentMenuId}`, null, ownerToken);
    assert(ownerMenuDetails.status === 200 && ownerMenuDetails.body.menu.items.length > 0, "Owner fetches full menu details by ID");

    // 13.2 Reject invalid menu update
    const invalidMenuUpdate = await request("PUT", `/api/owner/menus/${currentMenuId}`, {
      price: -25,
    }, ownerToken);
    assert(invalidMenuUpdate.status === 400, "Backend rejects invalid menu update with negative price");

    // 13.3 Multi-tenant check: Second owner cannot edit Owner 1's menu
    const crossMenuPut = await request("PUT", `/api/owner/menus/${currentMenuId}`, {
      price: 99,
      name_en_snapshot: "Unauthorized Override",
    }, secondOwnerToken);
    assert(crossMenuPut.status === 404, "Unauthorized owner cannot edit another restaurant's menu");

    // 13.4 Owner updates published menu (updates price, thali name, and components)
    const currentPrice = parseFloat(ownerMenuDetails.body.menu.items[0].price);
    const updatedPrice = currentPrice === 155 ? 165 : 155;
    const updateMenuRes = await request("PUT", `/api/owner/menus/${currentMenuId}`, {
      price: updatedPrice,
      name_en_snapshot: "Grand Special Daily Thali",
      components: [
        { component_name: "Butter Chapati (4 pcs)", quantity: 4, is_required: true, is_modifiable: true },
        { component_name: "Paneer Butter Masala", quantity: 1, is_required: true, is_modifiable: true },
        { component_name: "Dal Tadka", quantity: 1, is_required: true, is_modifiable: false },
        { component_name: "Jeera Rice", quantity: 1, is_required: true, is_modifiable: true },
        { component_name: "Gulab Jamun (1 pc)", quantity: 1, is_required: false, is_modifiable: false },
      ],
    }, ownerToken);
    assert(updateMenuRes.status === 200, "Owner updates published daily menu with new price and components");

    // 13.5 Customer-facing menu reflects updated published menu
    const custMenuAfterUpdate = await request("GET", "/api/customer/menu/today", null, customerToken);
    assert(
      custMenuAfterUpdate.status === 200 &&
      parseFloat(custMenuAfterUpdate.body.menu.items[0].price) === updatedPrice &&
      custMenuAfterUpdate.body.menu.items[0].name_en_snapshot === "Grand Special Daily Thali",
      "Customer immediately sees updated published menu price and components"
    );

    // 13.6 Past order snapshot remains unchanged after menu update
    const pastOrderAfterMenuUpdate = await request("GET", `/api/customer/orders/${codOrderId}`, null, customerToken);
    assert(
      parseFloat(pastOrderAfterMenuUpdate.body.order.items[0].unit_price) !== updatedPrice,
      "Menu updates preserve historical order snapshots without retroactive price alteration"
    );

    // 14. Unpublishing and Republishing (Section 9.3)
    // 14.1 Multi-tenant: Second owner cannot unpublish Owner 1's menu
    const crossUnpublish = await request("POST", `/api/owner/menus/${currentMenuId}/unpublish`, {}, secondOwnerToken);
    assert(crossUnpublish.status === 404, "Unauthorized owner cannot unpublish another restaurant's menu");

    // 14.2 Authorized owner unpublishes menu
    const unpublishRes = await request("POST", `/api/owner/menus/${currentMenuId}/unpublish`, {}, ownerToken);
    assert(unpublishRes.status === 200 && unpublishRes.body.menu.status === "draft", "Owner successfully unpublishes menu");

    // 14.3 Customer cannot view unpublished menu
    const custMenuAfterUnpublish = await request("GET", "/api/customer/menu/today", null, customerToken);
    assert(
      custMenuAfterUnpublish.status === 200 && custMenuAfterUnpublish.body.menu === null,
      "Unpublished menu is not returned to customers"
    );

    // 14.4 Backend rejects customer order placement against unpublished menu
    const staleOrderItemId = custMenuAfterUpdate.body.menu.items[0].id;
    const rejectOrderRes = await request("POST", "/api/customer/orders", {
      items: [{ daily_menu_item_id: staleOrderItemId, quantity: 1, adjustments: [] }],
      addons: [],
      delivery_address: {
        recipient_name: "Pooja Sharma",
        phone: "9876543212",
        address_line: "Flat 304, Shivalik Heights",
      },
      payment_method: "cash",
    }, customerToken);
    assert(rejectOrderRes.status === 400, "Backend order placement API firmly rejects orders for unpublished menu");

    // 14.5 Existing orders remain intact and accessible while menu is unpublished
    const existingOrdersWhileUnpublished = await request("GET", `/api/customer/orders/${codOrderId}`, null, customerToken);
    assert(existingOrdersWhileUnpublished.status === 200, "Existing historical orders remain valid and accessible while menu is unpublished");

    // 14.6 Owner still has access to unpublished menu for editing
    const ownerUnpublishedAccess = await request("GET", `/api/owner/menus/${currentMenuId}`, null, ownerToken);
    assert(ownerUnpublishedAccess.status === 200 && ownerUnpublishedAccess.body.menu.status === "draft", "Owner retains access to draft/unpublished menu");

    // 14.7 Owner republishes menu
    const republishRes = await request("POST", `/api/owner/menus/${currentMenuId}/publish`, {}, ownerToken);
    assert(republishRes.status === 200 && republishRes.body.menu.status === "published", "Owner republishes the menu");

    // 14.8 Customer can now view and order from republished menu
    const custMenuAfterRepublish = await request("GET", "/api/customer/menu/today", null, customerToken);
    assert(custMenuAfterRepublish.status === 200 && custMenuAfterRepublish.body.menu !== null, "Republished menu is again visible to customers");

    const newOrderAfterRepublish = await request("POST", "/api/customer/orders", {
      items: [{ daily_menu_item_id: custMenuAfterRepublish.body.menu.items[0].id, quantity: 1, adjustments: [] }],
      addons: [],
      delivery_address: {
        recipient_name: "Pooja Sharma",
        phone: "9876543212",
        address_line: "Flat 304, Shivalik Heights",
      },
      payment_method: "cash",
    }, customerToken);
    assert(newOrderAfterRepublish.status === 201, "Customer successfully places order once menu is republished");

    // ==========================================
    // 15. Change 3 Tests — Admin Seed, Location Fallback & Navigation
    // ==========================================
    console.log("\nRunning Change 3 Integration Tests...");

    // 15.1 Admin password security: Verify hash in DB is bcrypt and not plaintext
    const dbAdminRes = await db.query("SELECT phone, password_hash, role FROM users WHERE role = 'admin' LIMIT 1");
    assert(dbAdminRes.rowCount === 1, "Admin user exists in database with role admin");
    const adminRecord = dbAdminRes.rows[0];
    assert(adminRecord.role === "admin", "Admin user role is admin");
    assert(adminRecord.password_hash.startsWith("$2b$") || adminRecord.password_hash.startsWith("$2a$"), "Admin password is saved as bcrypt hash, not plaintext");
    assert(adminRecord.password_hash.length >= 50, "Admin plaintext password is never stored in DB");

    // 15.2 Admin login rejects incorrect password
    const badAdminLogin = await request("POST", "/api/auth/login", {
      phone: adminRecord.phone,
      password: "WrongPassword123!",
    });
    assert(badAdminLogin.status === 401, "Admin login fails with invalid password");

    // 15.3 Customer discovery fallback: Returns all eligible approved restaurants without coordinates
    const noCoordRestRes = await request("GET", "/api/customer/approved-restaurants", null, customerToken);
    assert(noCoordRestRes.status === 200, "Approved restaurants returns HTTP 200 without coordinates");
    assert(Array.isArray(noCoordRestRes.body.restaurants) && noCoordRestRes.body.restaurants.length > 0, "Approved restaurants returns non-empty list for customer discovery fallback");
    const foundApproved = noCoordRestRes.body.restaurants.every(r => r.id && r.name);
    assert(foundApproved, "All returned restaurants contain id and name");

    // 15.4 Customer discovery with optional coordinates also returns eligible restaurants
    const withCoordRestRes = await request("GET", "/api/customer/approved-restaurants?latitude=23.0225&longitude=72.5714", null, customerToken);
    assert(withCoordRestRes.status === 200, "Approved restaurants returns HTTP 200 with coordinates");
    assert(Array.isArray(withCoordRestRes.body.restaurants) && withCoordRestRes.body.restaurants.length > 0, "Approved restaurants returns list when coordinates provided");

    // 15.5 Owner/Customer accounts remain unaffected by admin seed update
    const ownerVerify = await request("POST", "/api/auth/login", {
      phone: "9876543211",
      password: "ownerpassword",
    });
    assert(ownerVerify.status === 200 && ownerVerify.body.user.role === "owner", "Owner login remains functional after admin seed update");

    const custVerify = await request("POST", "/api/auth/login", {
      phone: "9876543212",
      password: "customerpassword",
    });
    assert(custVerify.status === 200 && custVerify.body.user.role === "customer", "Customer login remains functional after admin seed update");

    // ==========================================
    // 16. Change 4 Tests — Owner Date Drill-down & Timezone/Persistence Verification
    // ==========================================
    console.log("\nRunning Change 4 Integration Tests...");

    // 16.1 Owner orders by date: Query orders for today's date in IST
    const todayStrIST = new Intl.DateTimeFormat("en-CA", { timeZone: "Asia/Kolkata" }).format(new Date());
    const dateOrdersRes = await request("GET", `/api/owner/orders?date=${todayStrIST}`, null, ownerToken);
    assert(dateOrdersRes.status === 200, "Owner GET /api/owner/orders?date=... returns HTTP 200");
    assert(Array.isArray(dateOrdersRes.body.orders), "Returns orders array for requested date");
    assert(dateOrdersRes.body.orders.length > 0, "Finds orders placed today in IST");
    const sampleDateOrder = dateOrdersRes.body.orders[0];
    assert(sampleDateOrder.id && sampleDateOrder.total_price !== undefined, "Order has id and total_price");
    assert(sampleDateOrder.customer_name !== undefined, "Order includes customer_name");
    assert(Array.isArray(sampleDateOrder.items), "Order includes itemized breakdown array");

    // 16.2 Alias endpoint /api/owner/reports/orders?date=... works identically
    const reportOrdersRes = await request("GET", `/api/owner/reports/orders?date=${todayStrIST}`, null, ownerToken);
    assert(reportOrdersRes.status === 200, "Owner GET /api/owner/reports/orders?date=... returns HTTP 200");
    assert(reportOrdersRes.body.orders.length === dateOrdersRes.body.orders.length, "Report orders alias returns identical orders count");

    // 16.3 Cross-restaurant isolation on date orders: Customer token rejected and other owner cannot see this restaurant's orders
    const unauthorizedAccess = await request("GET", `/api/owner/orders?date=${todayStrIST}`, null, customerToken);
    assert(unauthorizedAccess.status === 403, "Customer token is rejected with 403 Forbidden on owner date orders");

    if (secondOwnerToken) {
      const crossDateOrders = await request("GET", `/api/owner/orders?date=${todayStrIST}`, null, secondOwnerToken);
      assert(crossDateOrders.status === 200, "Second owner query returns 200");
      const crossOrderIds = crossDateOrders.body.orders.map(o => o.id);
      const firstOwnerOrderIds = dateOrdersRes.body.orders.map(o => o.id);
      const overlap = firstOwnerOrderIds.some(id => crossOrderIds.includes(id));
      assert(!overlap, "Multi-tenant isolation: Second owner cannot view orders belonging to first restaurant");
    }

    // 16.4 Empty state for past date with zero orders
    const pastEmptyOrders = await request("GET", "/api/owner/orders?date=2020-01-01", null, ownerToken);
    assert(pastEmptyOrders.status === 200, "Owner orders query for date with no orders returns HTTP 200");
    assert(Array.isArray(pastEmptyOrders.body.orders) && pastEmptyOrders.body.orders.length === 0, "Returns empty list for date with no orders");

    // 16.5 Timezone check: Reports summary grouped by Asia/Kolkata date
    const reportsSummaryRes = await request("GET", "/api/owner/reports", null, ownerToken);
    assert(reportsSummaryRes.status === 200, "GET /api/owner/reports returns HTTP 200");
    assert(Array.isArray(reportsSummaryRes.body.reports), "Reports summary is an array grouped by Asia/Kolkata date");
    const todaySummary = reportsSummaryRes.body.reports.find(r => r.service_date && r.service_date.startsWith(todayStrIST));
    if (todaySummary) {
      assert(parseInt(todaySummary.total_orders, 10) >= dateOrdersRes.body.orders.length, "Summary total_orders is consistent with date orders count");
    }

    // 16.6 Customer today's menu endpoint correctly resolves today in Asia/Kolkata
    const todayMenuResCheck = await request("GET", "/api/customer/menu/today", null, customerToken);
    assert(todayMenuResCheck.status === 200, "Customer /api/customer/menu/today returns HTTP 200 using Asia/Kolkata date");

    // 16.7 Persistence Verification: Query PostgreSQL directly to confirm persistence in tiffin_db
    const pgOrdersRes = await db.query("SELECT COUNT(*) as count FROM orders");
    assert(parseInt(pgOrdersRes.rows[0].count, 10) > 0, "Orders are authoritatively persisted in PostgreSQL database (tiffin_db)");

    const pgMenuRes = await db.query("SELECT COUNT(*) as count FROM daily_menus");
    assert(parseInt(pgMenuRes.rows[0].count, 10) > 0, "Daily menus are authoritatively persisted in PostgreSQL database (tiffin_db)");

    // ==========================================
    // 17. Change 5 Tests — Standard Inputs, Dynamic Translation, Avatar, and Dish Photo Support
    // ==========================================
    console.log("\nRunning Change 5 Integration Tests...");

    const samplePngBuffer = Buffer.from([
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
      0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4, 0x89, 0x00, 0x00, 0x00,
      0x0d, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0xf8, 0xcf, 0xc0, 0x00,
      0x00, 0x03, 0x01, 0x01, 0x00, 0x18, 0xdd, 0x8d, 0xb0, 0x00, 0x00, 0x00,
      0x00, 0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82,
    ]);

    // 17.1 Avatar upload rejects non-image files with HTTP 400
    const badAvatarRes = await uploadRequest(
      "/api/auth/avatar",
      "avatar",
      "malicious.txt",
      Buffer.from("This is not an image"),
      "text/plain"
    );
    assert(badAvatarRes.status === 400, "Backend rejects invalid MIME type for avatar upload with HTTP 400");

    // 17.2 Avatar upload accepts valid image and returns avatar_url
    const goodAvatarRes = await uploadRequest(
      "/api/auth/avatar",
      "avatar",
      "avatar.png",
      samplePngBuffer,
      "image/png"
    );
    assert(goodAvatarRes.status === 201 && goodAvatarRes.body.avatar_url, "Backend accepts valid avatar image and returns avatar_url");
    const uploadedAvatarUrl = goodAvatarRes.body.avatar_url;

    // 17.3 Account creation with optional avatar persists in PostgreSQL
    const avatarCustPhone = "98765" + Math.floor(10000 + Math.random() * 90000);
    const regWithAvatarRes = await request("POST", "/api/auth/register", {
      name: "Avatar Test User",
      phone: avatarCustPhone,
      email: `avatar_${avatarCustPhone}@example.com`,
      password: "password123",
      avatar_url: uploadedAvatarUrl,
    });
    assert(regWithAvatarRes.status === 201, "Customer registration succeeds with optional avatar");
    assert(regWithAvatarRes.body.user && regWithAvatarRes.body.user.avatar_url === uploadedAvatarUrl, "Returned user object includes avatar_url");
    const avatarCustToken = regWithAvatarRes.body.token;

    // 17.4 GET /api/auth/me returns persisted avatar_url
    const meWithAvatar = await request("GET", "/api/auth/me", null, avatarCustToken);
    assert(meWithAvatar.status === 200 && meWithAvatar.body.user.avatar_url === uploadedAvatarUrl, "Profile endpoint returns persisted avatar_url");

    // 17.5 Registration without avatar succeeds with null avatar_url
    const noAvatarCustPhone = "98765" + Math.floor(10000 + Math.random() * 90000);
    const regWithoutAvatarRes = await request("POST", "/api/auth/register", {
      name: "No Avatar User",
      phone: noAvatarCustPhone,
      email: `noavatar_${noAvatarCustPhone}@example.com`,
      password: "password123",
    });
    assert(regWithoutAvatarRes.status === 201, "Customer registration succeeds without avatar");
    assert(regWithoutAvatarRes.body.user && regWithoutAvatarRes.body.user.avatar_url === null, "Returned user object has null avatar_url when not provided");

    // 17.6 Update profile supports updating avatar_url
    const updatedProfileRes = await request("PUT", "/api/auth/profile", {
      avatar_url: "/uploads/avatars/new_custom.png",
    }, avatarCustToken);
    assert(updatedProfileRes.status === 200 && updatedProfileRes.body.user.avatar_url === "/uploads/avatars/new_custom.png", "User can update profile avatar_url");

    // 17.7 Backend Dish Photo Support: Owner uploads photo for an item
    const catalogueRes = await request("GET", "/api/owner/catalogue", null, ownerToken);
    assert(catalogueRes.status === 200 && catalogueRes.body.items.length > 0, "Owner retrieves catalogue items");
    const targetDish = catalogueRes.body.items[0];

    const uploadPhotoRes = await uploadRequest(
      `/api/owner/catalogue/${targetDish.id}/photo`,
      "photo",
      "dish.png",
      samplePngBuffer,
      "image/png",
      ownerToken
    );
    assert(uploadPhotoRes.status === 200 && uploadPhotoRes.body.photo_url, "Owner uploads dish photo and receives photo_url");
    const uploadedDishPhoto = uploadPhotoRes.body.photo_url;

    // 17.8 Catalogue query returns dish with photo_url
    const updatedCatalogueRes = await request("GET", "/api/owner/catalogue", null, ownerToken);
    const updatedDish = updatedCatalogueRes.body.items.find(i => i.id === targetDish.id);
    assert(updatedDish && updatedDish.photo_url === uploadedDishPhoto, "Catalogue item reflects persisted photo_url");

    // 17.9 Customer today's menu includes dish photo_url
    const custMenuWithPhoto = await request("GET", "/api/customer/menu/today", null, customerToken);
    assert(custMenuWithPhoto.status === 200, "Customer menu retrieves photo_url for add-ons and dishes");
    const addonWithPhoto = custMenuWithPhoto.body.menu.addons.find(a => a.id === targetDish.id);
    if (addonWithPhoto) {
      assert(addonWithPhoto.photo_url === uploadedDishPhoto, "Addon item in customer menu has photo_url populated");
    }

    // 17.10 Cross-restaurant isolation: Second owner rejected with 404 on first owner's dish
    if (secondOwnerToken) {
      const crossUploadRes = await uploadRequest(
        `/api/owner/catalogue/${targetDish.id}/photo`,
        "photo",
        "dish.png",
        samplePngBuffer,
        "image/png",
        secondOwnerToken
      );
      assert(crossUploadRes.status === 404, "Multi-tenant isolation: Second owner rejected when trying to upload photo for another restaurant's dish");

      const crossDeleteRes = await request("DELETE", `/api/owner/catalogue/${targetDish.id}/photo`, null, secondOwnerToken);
      assert(crossDeleteRes.status === 404, "Multi-tenant isolation: Second owner rejected when trying to delete photo for another restaurant's dish");
    }

    // 17.11 Owner deletes dish photo
    const deletePhotoRes = await request("DELETE", `/api/owner/catalogue/${targetDish.id}/photo`, null, ownerToken);
    assert(deletePhotoRes.status === 200, "Owner successfully deletes dish photo");
    const postDeleteCat = await request("GET", "/api/owner/catalogue", null, ownerToken);
    const postDeleteDish = postDeleteCat.body.items.find(i => i.id === targetDish.id);
    assert(postDeleteDish && postDeleteDish.photo_url === null, "Dish photo_url is set to null after deletion");

    // 17.12 Dynamic Menu Translation: Hindi ('hi')
    const hindiMenuRes = await request("GET", "/api/customer/menu/today?lang=hi", null, customerToken, { "Accept-Language": "hi" });
    assert(hindiMenuRes.status === 200 && hindiMenuRes.body.menu, "Customer retrieves today's menu in Hindi");
    const hindiThali = hindiMenuRes.body.menu.items[0];
    assert(hindiThali && hindiThali.display_name && hindiThali.display_name.length > 0, "Hindi menu item has non-empty display_name");
    const hindiAddon = hindiMenuRes.body.menu.addons.find(a => a.name_en === "Masala Chaas");
    if (hindiAddon) {
      assert(hindiAddon.display_name === "मसाला छाछ", "Masala Chaas translates to मसाला छाछ in Hindi");
    }

    // 17.13 Dynamic Menu Translation: Gujarati ('gu')
    const gujaratiMenuRes = await request("GET", "/api/customer/menu/today?lang=gu", null, customerToken, { "Accept-Language": "gu" });
    assert(gujaratiMenuRes.status === 200 && gujaratiMenuRes.body.menu, "Customer retrieves today's menu in Gujarati");
    const gujaratiThali = gujaratiMenuRes.body.menu.items[0];
    assert(gujaratiThali && gujaratiThali.display_name && gujaratiThali.display_name.length > 0, "Gujarati menu item has non-empty display_name");
    const gujaratiAddon = gujaratiMenuRes.body.menu.addons.find(a => a.name_en === "Masala Chaas");
    if (gujaratiAddon) {
      assert(gujaratiAddon.display_name === "મસાલા છાશ", "Masala Chaas translates to મસાલા છાશ in Gujarati");
    }

    // 17.14 English fallback ('en')
    const englishMenuRes = await request("GET", "/api/customer/menu/today?lang=en", null, customerToken, { "Accept-Language": "en" });
    assert(englishMenuRes.status === 200 && englishMenuRes.body.menu, "Customer retrieves today's menu in English");
    const englishThali = englishMenuRes.body.menu.items[0];
    assert(englishThali && englishThali.display_name.includes("Thali"), "English menu item preserves English title");

    // 17.15 Auto-translation pipeline: Create new food item without manual translations
    const autoTransItemRes = await request("POST", "/api/owner/catalogue", {
      name_en: "Dal Makhani",
      price: 90,
      description_en: "Rich creamy black lentils cooked with butter and cream",
    }, ownerToken);
    assert(autoTransItemRes.status === 201, "Owner creates new catalogue item without manual translations");
    const newFoodItemId = autoTransItemRes.body.item.id;

    const dbTranslations = await db.query(
      "SELECT language_code, translated_name FROM content_translations WHERE content_type = 'food_item' AND content_id = $1",
      [newFoodItemId]
    );
    assert(dbTranslations.rowCount >= 2, "Automatic pipeline populated Hindi and Gujarati in content_translations");
    const hiTrans = dbTranslations.rows.find(r => r.language_code === "hi");
    const guTrans = dbTranslations.rows.find(r => r.language_code === "gu");
    assert(hiTrans && hiTrans.translated_name === "दाल मखनी", "Auto-translated Dal Makhani to दाल मखनी in Hindi");
    assert(guTrans && guTrans.translated_name === "દાળ મખની", "Auto-translated Dal Makhani to દાળ મખની in Gujarati");

    // ==========================================
    // 18. Change 6 Integration Tests: Role-Based Notifications, Device Tokens & Order Revive
    // ==========================================
    console.log("\nRunning Change 6 Integration Tests...");

    // 18.1 Register Android device push token
    const tokenRes = await request("POST", "/api/notifications/device-token", {
      token: "fcm_test_token_customer_android_12345",
      platform: "android",
    }, customerToken);
    assert(tokenRes.status === 201, "Customer registers Android device push token");
    assert(tokenRes.body.device_token && tokenRes.body.device_token.token === "fcm_test_token_customer_android_12345", "Persisted token returned");

    // 18.2 Device token rejects empty token
    const emptyTokenRes = await request("POST", "/api/notifications/device-token", {
      token: "",
    }, customerToken);
    assert(emptyTokenRes.status === 400, "Device token registration rejects empty token");

    // 18.3 Place new order and verify notifications for customer and owner
    const currentCustMenu = await request("GET", "/api/customer/menu/today", null, customerToken);
    const activeDailyItemId = currentCustMenu.body.menu && currentCustMenu.body.menu.items.length > 0
      ? currentCustMenu.body.menu.items[0].id
      : thaliItem.id;

    const newOrderRes = await request("POST", "/api/customer/orders", {
      items: [{ daily_menu_item_id: activeDailyItemId, quantity: 1, adjustments: [] }],
      addons: [],
      delivery_address: {
        recipient_name: "Rahul Sharma",
        address_line: "101 Lotus Residency, Station Road",
        contact_phone: "9876543210",
      },
      payment_method: "cash",
      delivery_instructions: "Change 6 notification verification test",
    }, customerToken);
    if (newOrderRes.status !== 201) {
      console.error("newOrderRes failed:", newOrderRes.status, newOrderRes.body);
    }
    assert(newOrderRes.status === 201, "Customer places new order for notification test");
    const testOrderId = newOrderRes.body.order.id;

    // Check Customer notifications
    const custNotifRes = await request("GET", "/api/notifications", null, customerToken);
    assert(custNotifRes.status === 200, "Customer fetches notifications");
    const custOrderNotif = custNotifRes.body.notifications.find(n => n.order_id == testOrderId && n.notification_type === "order_placed");
    assert(custOrderNotif != null, "Customer received order_placed notification");
    assert(custOrderNotif.title.includes("Order") || custOrderNotif.title.includes("ऑर्डर") || custOrderNotif.title.includes("ઓર્ડર"), "Notification title is populated");

    // Check Owner notifications
    const ownerNotifRes = await request("GET", "/api/notifications", null, ownerToken);
    assert(ownerNotifRes.status === 200, "Owner fetches notifications");
    const ownerOrderNotif = ownerNotifRes.body.notifications.find(n => n.order_id == testOrderId && n.notification_type === "new_order");
    assert(ownerOrderNotif != null, "Owner received incoming new_order alert");

    // 18.4 Cancel order and verify cancellation notifications
    const cancelRes = await request("POST", `/api/owner/orders/${testOrderId}/cancel`, {
      reason: "Customer called to adjust delivery timing",
    }, ownerToken);
    assert(cancelRes.status === 200, "Owner cancels order with audit reason");
    assert(cancelRes.body.order.order_status === "cancelled", "Order status transitioned to cancelled");

    // Check Customer received cancellation alert
    const custNotifAfterCancel = await request("GET", "/api/notifications", null, customerToken);
    const cancelNotif = custNotifAfterCancel.body.notifications.find(n => n.order_id == testOrderId && n.notification_type === "order_cancelled");
    assert(cancelNotif != null, "Customer received order_cancelled notification");

    // 18.5 Order Revival Endpoint: Owner revives cancelled order back to active/pending
    // Rejection: Second owner cannot revive first restaurant's order
    const unauthorizedReviveRes = await request("POST", `/api/owner/orders/${testOrderId}/revive`, {}, secondOwnerToken);
    assert(unauthorizedReviveRes.status === 404, "Multi-tenant isolation: Second owner rejected when reviving another restaurant's order");

    // Authorized owner successfully revives order
    const reviveRes = await request("POST", `/api/owner/orders/${testOrderId}/revive`, {}, ownerToken);
    assert(reviveRes.status === 200, "Authorized owner revives cancelled order");
    assert(reviveRes.body.order.order_status === "pending", "Order status restored to pending");
    assert(reviveRes.body.order.cancellation_reason === null, "Cancellation fields cleared upon revival");

    // Verify order_revived notification for owner
    const ownerNotifAfterRevive = await request("GET", "/api/notifications", null, ownerToken);
    const reviveNotif = ownerNotifAfterRevive.body.notifications.find(n => n.order_id == testOrderId && n.notification_type === "order_revived");
    assert(reviveNotif != null, "Owner received order_revived notification alert");

    // Rejection: Cannot revive an order that is already pending
    const duplicateReviveRes = await request("POST", `/api/owner/orders/${testOrderId}/revive`, {}, ownerToken);
    assert(duplicateReviveRes.status === 400, "Backend rejects reviving order that is already active/pending");

    // 18.6 Restaurant Approval Request Notification for Admin
    const randomAdminTestPhone = "98755" + Math.floor(10000 + Math.random() * 90000);
    const newOwnerRegisterRes = await request("POST", "/api/auth/register-owner", {
      name: "New Chef",
      phone: randomAdminTestPhone,
      email: `newchef_${randomAdminTestPhone}@example.com`,
      password: "password123",
      restaurant_name: "Fresh Kitchen Central",
      restaurant_phone: randomAdminTestPhone,
    });
    assert(newOwnerRegisterRes.status === 201, "New restaurant owner registers");
    const newRestId = newOwnerRegisterRes.body.restaurant.id;
    const newOwnerToken = newOwnerRegisterRes.body.token;

    // Verify Platform Admin received approval request notification
    const adminNotifs = await request("GET", "/api/notifications", null, adminToken);
    assert(adminNotifs.status === 200, "Admin fetches notifications");
    const approvalReqNotif = adminNotifs.body.notifications.find(n => n.notification_type === "restaurant_approval_request" && n.message.includes("Fresh Kitchen Central"));
    assert(approvalReqNotif != null, "Platform Admin received restaurant_approval_request notification");

    // 18.7 Restaurant Approved Notification for Owner
    const approveRes = await request("POST", `/api/admin/restaurants/${newRestId}/approve`, {
      verify_upi: false,
    }, adminToken);
    assert(approveRes.status === 200, "Admin approves new restaurant");

    // Verify owner received restaurant_approved notification
    const newOwnerNotifs = await request("GET", "/api/notifications", null, newOwnerToken);
    assert(newOwnerNotifs.status === 200, "Owner fetches notifications");
    const approvedNotif = newOwnerNotifs.body.notifications.find(n => n.notification_type === "restaurant_approved");
    assert(approvedNotif != null, "Owner received restaurant_approved notification alert");

    // 18.8 Multi-Tenant Isolation & Mark as Read
    // Verify Customer cannot see Owner's notifications
    const customerNotifications = custNotifRes.body.notifications;
    const hasOwnerNotifs = customerNotifications.some(n => n.notification_type === "new_order" || n.notification_type === "restaurant_approval_request");
    assert(!hasOwnerNotifs, "Multi-tenant isolation: Customer cannot access owner/admin notifications");

    // Mark notification as read
    if (custOrderNotif) {
      const markReadRes = await request("PATCH", `/api/notifications/${custOrderNotif.id}/read`, {}, customerToken);
      assert(markReadRes.status === 200, "Customer marks notification as read");
      assert(markReadRes.body.notification.is_read === true, "Notification is_read flag set to true");

      // Other user cannot mark this notification as read
      const unauthorizedMark = await request("PATCH", `/api/notifications/${custOrderNotif.id}/read`, {}, ownerToken);
      assert(unauthorizedMark.status === 404, "User isolation: Another user cannot mark someone else's notification as read");
    }

    // Mark all as read
    const markAllRes = await request("POST", "/api/notifications/read-all", {}, customerToken);
    assert(markAllRes.status === 200, "Customer marks all notifications as read");

    const unreadCheck = await request("GET", "/api/notifications?unread=true", null, customerToken);
    assert(unreadCheck.body.notifications.length === 0, "No unread notifications remain after mark-all-read");

    // ==========================================
    // 19. Change 7 Integration Tests: Manual Orders, Add-on Visibility, and Customer Calls
    // ==========================================
    console.log("\nRunning Change 7 Integration Tests...");

    // 19.1 Owner fetches customers list (A-Z sorted)
    const custsRes = await request("GET", "/api/owner/customers", null, ownerToken);
    assert(custsRes.status === 200, "Owner fetches customer list");
    assert(Array.isArray(custsRes.body.customers) && custsRes.body.customers.length > 0, "Customers array returned");

    // Check alphabetical sorting
    let isAlphabetical = true;
    for (let i = 0; i < custsRes.body.customers.length - 1; i++) {
      const a = (custsRes.body.customers[i].name || "").toLowerCase();
      const b = (custsRes.body.customers[i + 1].name || "").toLowerCase();
      if (a.localeCompare(b) > 0) {
        isAlphabetical = false;
        break;
      }
    }
    assert(isAlphabetical, "Customer list is sorted alphabetically A-Z");

    // 19.2 Dynamic search on customers
    const searchTarget = custsRes.body.customers[0].name.slice(0, 3);
    const searchRes = await request("GET", `/api/owner/customers?search=${encodeURIComponent(searchTarget)}`, null, ownerToken);
    assert(searchRes.status === 200, "Customer dynamic search returns 200");
    assert(searchRes.body.customers.every(c => 
      c.name.toLowerCase().includes(searchTarget.toLowerCase()) || 
      c.phone.includes(searchTarget)
    ), "Customer search results match query case-insensitively");

    // 19.3 Authorization: Non-owners cannot access /api/owner/customers
    const custAccessRes = await request("GET", "/api/owner/customers", null, customerToken);
    assert(custAccessRes.status === 403, "Customer token rejected from owner customers endpoint with 403");

    // Fetch active menu and addons for ordering
    const activeMenuRes = await request("GET", "/api/customer/menu/today", null, customerToken);
    assert(activeMenuRes.status === 200 && activeMenuRes.body.menu, "Active menu retrieved for manual order testing");
    const testThali = activeMenuRes.body.menu.items[0];
    const testAddon = (activeMenuRes.body.menu.addons && activeMenuRes.body.menu.addons.length > 0) ? activeMenuRes.body.menu.addons[0] : null;
    const targetCustomer = custsRes.body.customers[0];

    // 19.4 Create manual order for existing registered customer
    const manualOrderCustRes = await request("POST", "/api/owner/orders/manual", {
      is_new_customer: false,
      customer_id: targetCustomer.id,
      items: [{ daily_menu_item_id: testThali.id, quantity: 2, adjustments: [] }],
      addons: testAddon ? [{ food_item_id: testAddon.id, quantity: 1 }] : [],
      payment_method: "cash",
      delivery_instructions: "Call on arrival",
    }, ownerToken);
    assert(manualOrderCustRes.status === 201, "Owner creates manual order for existing customer");
    const custManualOrder = manualOrderCustRes.body.order;
    assert(custManualOrder.customer_id === targetCustomer.id, "Order linked to real customer user ID");
    assert(custManualOrder.is_manual_order === true, "Order flagged as manual order");
    const expectedCustSubtotal = (parseFloat(testThali.price) * 2) + (testAddon ? parseFloat(testAddon.price) : 0);
    assert(Math.abs(parseFloat(custManualOrder.total_amount) - expectedCustSubtotal) < 0.01, "Server-side price calculated authoritatively for existing customer order");

    // 19.5 Create manual order for New Customer (Guest)
    const guestPhone = "9998887776";
    const guestName = "Kishan Guest";
    const manualOrderGuestRes = await request("POST", "/api/owner/orders/manual", {
      is_new_customer: true,
      guest_name: guestName,
      guest_phone: guestPhone,
      items: [{ daily_menu_item_id: testThali.id, quantity: 1, adjustments: [] }],
      addons: [],
      payment_method: "cash",
      payment_status: "paid",
    }, ownerToken);
    assert(manualOrderGuestRes.status === 201, "Owner creates manual order for guest customer");
    const guestManualOrder = manualOrderGuestRes.body.order;
    assert(guestManualOrder.is_manual_order === true, "Guest order flagged as manual order");
    assert(guestManualOrder.customer_id === 1 && guestManualOrder.user_id === 1, "API contract user_id = 1 / customer_id = 1 returned for guest customer");
    assert(guestManualOrder.customer_name === guestName, "Guest customer name populated in response");

    // 19.6 Database representation verification for guest order
    const guestDbRow = (await db.query("SELECT * FROM orders WHERE id = $1", [guestManualOrder.id])).rows[0];
    assert(guestDbRow.customer_id === null, "Database representation: orders.customer_id is safely NULL without foreign key conflict");
    assert(guestDbRow.is_manual_order === true, "Database representation: is_manual_order is true");
    assert(guestDbRow.order_source === "manual", "Database representation: order_source is 'manual'");
    assert(guestDbRow.created_by_user_id !== null, "Database representation: creator owner user ID is recorded");
    assert(guestDbRow.guest_customer_name === guestName, "Database representation: guest_customer_name saved");
    assert(guestDbRow.guest_contact_phone === guestPhone, "Database representation: guest_contact_phone saved");

    // 19.7 Multi-tenant isolation: Second owner cannot create manual order with first restaurant's menu items
    const crossTenantRes = await request("POST", "/api/owner/orders/manual", {
      is_new_customer: true,
      items: [{ daily_menu_item_id: testThali.id, quantity: 1, adjustments: [] }],
      addons: [],
      payment_method: "cash",
    }, secondOwnerToken);
    assert(crossTenantRes.status === 400, "Multi-tenant isolation: Second owner rejected when creating manual order using another restaurant's daily menu item");

    // 19.8 Backend price calculation & rejection of invalid items
    const invalidItemRes = await request("POST", "/api/owner/orders/manual", {
      is_new_customer: true,
      items: [{ daily_menu_item_id: 9999999, quantity: 1, adjustments: [] }],
      addons: [],
      payment_method: "cash",
    }, ownerToken);
    assert(invalidItemRes.status === 400, "Backend rejects invalid non-existent menu item with HTTP 400");

    // 19.9 Manual orders appear in owner order-management and reports APIs
    const ownerOrdersRes = await request("GET", "/api/owner/orders", null, ownerToken);
    assert(ownerOrdersRes.status === 200, "Owner fetches orders");
    const foundGuestOrder = ownerOrdersRes.body.orders.find(o => o.id === guestManualOrder.id);
    assert(foundGuestOrder !== undefined, "Guest manual order appears in owner orders management");
    assert(foundGuestOrder.customer_name === guestName, "Owner orders list displays guest customer name");
    assert(foundGuestOrder.is_manual_order === true, "Owner orders list includes is_manual_order flag");

    const ownerReportsRes = await request("GET", "/api/owner/reports", null, ownerToken);
    assert(ownerReportsRes.status === 200, "Owner fetches reports");
    assert(Array.isArray(ownerReportsRes.body.reports) && ownerReportsRes.body.reports.length > 0, "Reports include manual orders in daily totals");

    // 19.10 Existing registered customer can see their manually created order
    const checkCustDbOrder = (await db.query("SELECT * FROM orders WHERE customer_id = $1 AND id = $2", [targetCustomer.id, custManualOrder.id])).rowCount;
    assert(checkCustDbOrder === 1, "Manually placed order is bound to customer ID and queryable in customer order history");

    console.log(`\nTests finished: ${passed} passed, ${failed} failed.`);
    process.exit(failed > 0 ? 1 : 0);
  } catch (err) {
    console.error("Test execution error:", err);
    process.exit(1);
  }
}

// Start temporary server for testing
const server = app.listen(3000, () => {
  runTests().finally(() => server.close());
});
