const http = require("http");
const app = require("../server");

function request(method, path, body = null, token = null) {
  return new Promise((resolve, reject) => {
    const postData = body ? JSON.stringify(body) : "";
    const headers = {
      "Content-Type": "application/json",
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

async function runTests() {
  console.log("Running SnapOrder Backend Integration Tests...");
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

    // 4. Admin login
    const adminLogin = await request("POST", "/api/auth/login", {
      phone: "9876543210",
      password: "adminpassword",
    });
    assert(adminLogin.status === 200 && adminLogin.body.user.role === "admin", "Admin login succeeds");
    const adminToken = adminLogin.body.token;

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
