process.env.PORT = "3002";

const http = require("http");
const fs = require("fs");
const path = require("path");
const jwt = require("jsonwebtoken");
const app = require("../server");
const db = require("../config/db");

const TEST_PORT = 3002;

function request(method, reqPath, body = null, token = null, customHeaders = {}) {
  return new Promise((resolve, reject) => {
    const postData = body ? JSON.stringify(body) : "";
    const headers = {
      "Content-Type": "application/json",
      ...customHeaders,
    };
    if (token) headers["Authorization"] = `Bearer ${token}`;
    if (body) headers["Content-Length"] = Buffer.byteLength(postData);

    const req = http.request(
      { hostname: "localhost", port: TEST_PORT, path: reqPath, method, headers },
      (res) => {
        let data = "";
        res.on("data", (chunk) => (data += chunk));
        res.on("end", () => {
          try {
            resolve({ status: res.statusCode, body: data ? JSON.parse(data) : {} });
          } catch (_) {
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

function multipartRequest(reqPath, fields = {}, files = [], token = null) {
  return new Promise((resolve, reject) => {
    const boundary = "----DreamThaliChange10Boundary" + Math.random().toString(36).slice(2);
    const crlf = "\r\n";
    const chunks = [];

    for (const [key, val] of Object.entries(fields)) {
      if (val === undefined || val === null) continue;
      chunks.push(
        Buffer.from(
          `--${boundary}${crlf}` +
            `Content-Disposition: form-data; name="${key}"${crlf}${crlf}` +
            `${val}${crlf}`
        )
      );
    }

    for (const f of files) {
      chunks.push(
        Buffer.from(
          `--${boundary}${crlf}` +
            `Content-Disposition: form-data; name="${f.fieldName}"; filename="${f.filename}"${crlf}` +
            `Content-Type: ${f.mimeType}${crlf}${crlf}`
        )
      );
      chunks.push(f.buffer);
      chunks.push(Buffer.from(crlf));
    }

    chunks.push(Buffer.from(`--${boundary}--${crlf}`));
    const payload = Buffer.concat(chunks);

    const headers = {
      "Content-Type": `multipart/form-data; boundary=${boundary}`,
      "Content-Length": payload.length,
    };
    if (token) headers["Authorization"] = `Bearer ${token}`;

    const req = http.request(
      { hostname: "localhost", port: TEST_PORT, path: reqPath, method: "POST", headers },
      (res) => {
        let data = "";
        res.on("data", (c) => (data += c));
        res.on("end", () => {
          try {
            resolve({ status: res.statusCode, body: data ? JSON.parse(data) : {} });
          } catch (_) {
            resolve({ status: res.statusCode, raw: data });
          }
        });
      }
    );
    req.on("error", reject);
    req.write(payload);
    req.end();
  });
}

const samplePngBuffer = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==",
  "base64"
);

// Minimal valid JPEG SOI + APP0 header
const sampleJpegBuffer = Buffer.from([
  0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0x49, 0x46, 0x00, 0x01, 0xff, 0xd9,
]);

function diskPathFromUrl(urlPath) {
  if (!urlPath || !urlPath.startsWith("/uploads/")) return null;
  return path.join(__dirname, "..", urlPath.replace(/^\/+/, ""));
}

async function runChange10Tests() {
  console.log("==============================================");
  console.log(" Running Change 10 End-to-End Integration Tests");
  console.log("==============================================");

  let passed = 0;
  let failed = 0;
  const createdFiles = [];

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
    // Login seeded users
    const ownerLogin = await request("POST", "/api/auth/login", {
      phone: "9876543211",
      password: "ownerpassword",
    });
    assert(ownerLogin.status === 200 && ownerLogin.body.token, "Owner logged in");
    const ownerToken = ownerLogin.body.token;

    const custLogin = await request("POST", "/api/auth/login", {
      phone: "9876543212",
      password: "customerpassword",
    });
    assert(custLogin.status === 200 && custLogin.body.token, "Customer logged in");
    const customerToken = custLogin.body.token;
    const customerId = custLogin.body.user.id;

    const adminRow = (
      await db.query("SELECT id, phone, role FROM users WHERE role = 'admin' LIMIT 1")
    ).rows[0];
    assert(Boolean(adminRow), "Admin user exists");
    const adminToken = jwt.sign(
      { userId: adminRow.id, role: "admin" },
      process.env.JWT_SECRET || "fallback_secret"
    );

    // =====================================================
    // SECTION A: Restaurant Image Upload During Registration
    // =====================================================
    console.log("\n[A] Restaurant Registration Image Tests...");

    // A1. Register with valid PNG restaurant photo + optional owner avatar (multipart)
    const regPhone1 = "91111" + Math.floor(10000 + Math.random() * 89999);
    const regWithPhoto = await multipartRequest(
      "/api/auth/register-owner",
      {
        name: "Photo Owner",
        phone: regPhone1,
        email: `photoowner_${regPhone1}@example.com`,
        password: "password123",
        restaurant_name: "Royal Photo Kitchen",
        restaurant_phone: regPhone1,
        restaurant_address: "Satellite, Ahmedabad",
        auto_upi_verification_enabled: "false",
      },
      [
        { fieldName: "restaurant_photo", filename: "kitchen.png", mimeType: "image/png", buffer: samplePngBuffer },
        { fieldName: "avatar", filename: "owner.jpg", mimeType: "image/jpeg", buffer: sampleJpegBuffer },
      ]
    );
    assert(regWithPhoto.status === 201, "Owner registration with restaurant photo succeeds");
    const regRest = regWithPhoto.body.restaurant;
    const regUser = regWithPhoto.body.user;
    assert(
      regRest && regRest.photo_url && regRest.photo_url.startsWith("/uploads/restaurants/"),
      "Restaurant photo_url stored under /uploads/restaurants/"
    );
    assert(
      regUser && regUser.avatar_url && regUser.avatar_url.startsWith("/uploads/avatars/"),
      "Owner personal avatar_url stored separately under /uploads/avatars/"
    );
    assert(regRest.auto_upi_verification_enabled === false, "Auto UPI verification remains OFF by default");
    if (regRest?.photo_url) createdFiles.push(diskPathFromUrl(regRest.photo_url));
    if (regUser?.avatar_url) createdFiles.push(diskPathFromUrl(regUser.avatar_url));

    // Verify image reachable via static route & visible to admin while pending
    const staticCheck = await request("GET", regRest.photo_url);
    assert(staticCheck.status === 200, "Uploaded restaurant photo is served via static /uploads route");

    const pendingAdminList = await request("GET", "/api/admin/restaurants?status=pending", null, adminToken);
    const pendingFound = (pendingAdminList.body.data || []).find((r) => r.id === regRest.id);
    assert(
      pendingFound && pendingFound.photo_url === regRest.photo_url,
      "Pending restaurant retains photo_url in admin review queue"
    );

    // Approve restaurant and verify photo remains & customer sees it
    const approveRes = await request("POST", `/api/admin/restaurants/${regRest.id}/approve`, {}, adminToken);
    assert(approveRes.status === 200 && approveRes.body.restaurant.photo_url === regRest.photo_url, "Approved restaurant retains photo_url");

    const approvedListRes = await request("GET", "/api/customer/approved-restaurants", null, customerToken);
    const approvedFound = (approvedListRes.body.restaurants || []).find((r) => r.id === regRest.id);
    assert(
      approvedFound && approvedFound.photo_url === regRest.photo_url,
      "Customer approved restaurants API returns restaurant photo_url"
    );

    // A2. Register without restaurant image -> photo_url is null
    const regPhone2 = "92222" + Math.floor(10000 + Math.random() * 89999);
    const regNoPhoto = await request("POST", "/api/auth/register-owner", {
      name: "No Photo Owner",
      phone: regPhone2,
      email: `nophotoowner_${regPhone2}@example.com`,
      password: "password123",
      restaurant_name: "Fallback Kitchen",
      restaurant_phone: regPhone2,
    });
    assert(regNoPhoto.status === 201 && regNoPhoto.body.restaurant.photo_url === null, "Registration without photo sets photo_url to null");

    // A3. Spoofed MIME type (image/png header with text content) rejected via magic bytes
    const regPhoneBad = "93333" + Math.floor(10000 + Math.random() * 89999);
    const beforeFilesCount = fs.existsSync(path.join(__dirname, "../uploads/restaurants"))
      ? fs.readdirSync(path.join(__dirname, "../uploads/restaurants")).length
      : 0;

    const regSpoofed = await multipartRequest(
      "/api/auth/register-owner",
      {
        name: "Spoof Owner",
        phone: regPhoneBad,
        email: `spoofowner_${regPhoneBad}@example.com`,
        password: "password123",
        restaurant_name: "Bad Kitchen",
        restaurant_phone: regPhoneBad,
      },
      [
        {
          fieldName: "restaurant_photo",
          filename: "evil.png",
          mimeType: "image/png",
          buffer: Buffer.from("NOT_A_REAL_PNG_FILE_CONTENT"),
        },
      ]
    );
    assert(regSpoofed.status === 400, "Registration rejects spoofed image content (magic bytes validation)");
    const afterSpoofFilesCount = fs.existsSync(path.join(__dirname, "../uploads/restaurants"))
      ? fs.readdirSync(path.join(__dirname, "../uploads/restaurants")).length
      : 0;
    assert(beforeFilesCount === afterSpoofFilesCount, "Rejected spoofed upload leaves zero orphaned files");

    // A4. Duplicate phone with valid image fails 409 and cleans up uploaded file
    const regDuplicate = await multipartRequest(
      "/api/auth/register-owner",
      {
        name: "Dup Owner",
        phone: regPhone1,
        email: `dupowner_${regPhone1}@example.com`,
        password: "password123",
        restaurant_name: "Dup Kitchen",
        restaurant_phone: regPhone1,
      },
      [
        { fieldName: "restaurant_photo", filename: "kitchen.png", mimeType: "image/png", buffer: samplePngBuffer },
      ]
    );
    assert(regDuplicate.status === 409, "Duplicate phone registration fails cleanly with 409");
    const afterDupFilesCount = fs.existsSync(path.join(__dirname, "../uploads/restaurants"))
      ? fs.readdirSync(path.join(__dirname, "../uploads/restaurants")).length
      : 0;
    assert(beforeFilesCount === afterDupFilesCount, "Failed duplicate registration cleans up uploaded restaurant photo");

    // A5. Customer cannot upload restaurant photo (403)
    const custUploadRest = await multipartRequest(
      "/api/owner/restaurant/photo",
      {},
      [{ fieldName: "photo", filename: "hack.png", mimeType: "image/png", buffer: samplePngBuffer }],
      customerToken
    );
    assert(custUploadRest.status === 403, "Customer cannot upload restaurant photo (403 Forbidden)");

    // =====================================================
    // SECTION B: Profile Image Upload Fix (Customer, Owner, Admin)
    // =====================================================
    console.log("\n[B] Profile Image Upload Tests (All Roles)...");

    // B1. Unauthenticated access to /api/auth/profile/avatar rejected
    const unauthAvatar = await multipartRequest(
      "/api/auth/profile/avatar",
      {},
      [{ fieldName: "avatar", filename: "a.png", mimeType: "image/png", buffer: samplePngBuffer }]
    );
    assert(unauthAvatar.status === 401, "Unauthenticated POST /api/auth/profile/avatar returns 401");

    // B2. Simulate Flutter's previous application/octet-stream behavior WITH valid PNG bytes -> works too!
    const octetCustomerUpload = await multipartRequest(
      "/api/auth/profile/avatar",
      {},
      [{ fieldName: "avatar", filename: "scaled.jpg", mimeType: "application/octet-stream", buffer: samplePngBuffer }],
      customerToken
    );
    assert(
      octetCustomerUpload.status === 200 && octetCustomerUpload.body.avatar_url,
      "Customer profile avatar upload succeeds (including octet-stream fallback with valid magic bytes)"
    );
    const custAvatar1 = octetCustomerUpload.body.avatar_url;

    // Verify persistence across /me and fresh login
    const custMe = await request("GET", "/api/auth/me", null, customerToken);
    assert(custMe.body.user.avatar_url === custAvatar1, "Customer avatar_url persists in GET /api/auth/me");
    const custRelogin = await request("POST", "/api/auth/login", {
      phone: "9876543212",
      password: "customerpassword",
    });
    assert(custRelogin.body.user.avatar_url === custAvatar1, "Customer avatar_url persists after fresh login");

    // Replace customer avatar -> old file deleted safely
    const custUpload2 = await multipartRequest(
      "/api/auth/profile/avatar",
      {},
      [{ fieldName: "avatar", filename: "new.jpg", mimeType: "image/jpeg", buffer: sampleJpegBuffer }],
      customerToken
    );
    assert(custUpload2.status === 200 && custUpload2.body.avatar_url !== custAvatar1, "Customer replaces profile avatar");
    assert(!fs.existsSync(diskPathFromUrl(custAvatar1)), "Replaced customer avatar file is safely deleted from disk");
    const custAvatar2 = custUpload2.body.avatar_url;
    createdFiles.push(diskPathFromUrl(custAvatar2));

    // Delete customer avatar -> restores null for initials fallback & deletes file
    const delCustAvatar = await request("DELETE", "/api/auth/profile/avatar", null, customerToken);
    assert(delCustAvatar.status === 200 && delCustAvatar.body.user.avatar_url === null, "Customer deletes profile avatar (null for initials fallback)");
    assert(!fs.existsSync(diskPathFromUrl(custAvatar2)), "Deleted customer avatar file is removed from disk");

    // B3. Owner profile avatar upload + separate restaurant photo update (no cross-overwrite!)
    const ownerAvatarUpload = await multipartRequest(
      "/api/auth/profile/avatar",
      {},
      [{ fieldName: "avatar", filename: "owner.png", mimeType: "image/png", buffer: samplePngBuffer }],
      ownerToken
    );
    assert(ownerAvatarUpload.status === 200 && ownerAvatarUpload.body.avatar_url, "Owner updates personal profile avatar");
    const ownerPersonalAvatar = ownerAvatarUpload.body.avatar_url;
    createdFiles.push(diskPathFromUrl(ownerPersonalAvatar));

    const ownerRestPhotoUpload = await multipartRequest(
      "/api/owner/restaurant/photo",
      {},
      [{ fieldName: "photo", filename: "rest.png", mimeType: "image/png", buffer: samplePngBuffer }],
      ownerToken
    );
    assert(ownerRestPhotoUpload.status === 200 && ownerRestPhotoUpload.body.photo_url, "Owner updates restaurant photo separately");
    const ownerRestPhoto = ownerRestPhotoUpload.body.photo_url;
    createdFiles.push(diskPathFromUrl(ownerRestPhoto));

    const ownerMeAfter = await request("GET", "/api/auth/me", null, ownerToken);
    assert(ownerMeAfter.body.user.avatar_url === ownerPersonalAvatar, "Owner personal avatar unchanged after restaurant photo update");
    assert(ownerMeAfter.body.restaurant.photo_url === ownerRestPhoto, "Owner restaurant photo persisted distinctly");

    // B4. Admin profile avatar upload
    const adminAvatarUpload = await multipartRequest(
      "/api/auth/profile/avatar",
      {},
      [{ fieldName: "avatar", filename: "admin.png", mimeType: "image/png", buffer: samplePngBuffer }],
      adminToken
    );
    assert(adminAvatarUpload.status === 200 && adminAvatarUpload.body.avatar_url, "Platform Administrator updates profile avatar");
    createdFiles.push(diskPathFromUrl(adminAvatarUpload.body.avatar_url));
    const adminMe = await request("GET", "/api/auth/me", null, adminToken);
    assert(adminMe.body.user.avatar_url === adminAvatarUpload.body.avatar_url, "Admin avatar_url persists on GET /api/auth/me");

    // Clear admin avatar cleanly
    await request("DELETE", "/api/auth/profile/avatar", null, adminToken);

    // =====================================================
    // SECTION C: Delivered & Pending End-to-End Flow
    // =====================================================
    console.log("\n[C] Delivered & Pending Workflow Tests...");

    // Ensure customer is linked to Owner 1's restaurant & place two unpaid COD orders
    const menuRes = await request("GET", "/api/customer/menu/today", null, customerToken);
    const thaliItem = menuRes.body.menu.items[0];
    const orderTotal = parseFloat(thaliItem.price);

    const reportsBefore = await request("GET", "/api/owner/reports/daily", null, ownerToken);
    const collectedBefore = (reportsBefore.body.reports || []).reduce(
      (sum, r) => sum + parseFloat(r.collected_sales || 0),
      0
    );

    const custOrderRes1 = await request(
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
        payment_method: "cash",
      },
      customerToken
    );
    assert(custOrderRes1.status === 201, "Customer placed unpaid COD Order 1");
    const order1Id = custOrderRes1.body.order.id;

    // C1. Cross-restaurant isolation on deliver-pending
    const secondOwnerToken = regWithPhoto.body.token;
    const crossDeliverPending = await request(
      "POST",
      `/api/owner/orders/${order1Id}/deliver-pending`,
      {},
      secondOwnerToken
    );
    assert(crossDeliverPending.status === 404, "Other owner cannot mark order Delivered & Pending (404)");

    // C2. Owner marks Order 1 as Delivered & Pending
    const dpRes1 = await request("POST", `/api/owner/orders/${order1Id}/deliver-pending`, {}, ownerToken);
    assert(dpRes1.status === 200 && dpRes1.body.success === true, "Owner marks Order 1 as Delivered & Pending (HTTP 200)");
    assert(dpRes1.body.order.order_status === "delivered", "Order status updated to delivered");
    assert(
      Math.abs(parseFloat(dpRes1.body.outstanding_amount) - orderTotal) < 0.01,
      "Outstanding amount matches order total"
    );

    // Verify payment stays pending (NOT paid!)
    const payRow1 = (await db.query("SELECT * FROM payments WHERE order_id = $1", [order1Id])).rows[0];
    assert(payRow1.payment_status === "pending", "Payment record stays 'pending' (not silently marked paid)");

    // C3. Collected revenue did NOT increase for unpaid Delivered & Pending order
    const reportsAfterDP = await request("GET", "/api/owner/reports/daily", null, ownerToken);
    const collectedAfterDP = (reportsAfterDP.body.reports || []).reduce(
      (sum, r) => sum + parseFloat(r.collected_sales || 0),
      0
    );
    assert(
      Math.abs(collectedAfterDP - collectedBefore) < 0.01,
      "Collected revenue excluded unpaid Delivered & Pending amount"
    );

    // C4. Double-tap / retry idempotency: call deliver-pending again on same order
    const dpRetry = await request("POST", `/api/owner/orders/${order1Id}/deliver-pending`, {}, ownerToken);
    assert(dpRetry.status === 200 && dpRetry.body.already_processed === true, "Retry on Delivered & Pending returns idempotent 200");

    const ledgerRows1 = (
      await db.query(
        "SELECT * FROM customer_balance_ledger WHERE order_id = $1 AND entry_type = 'pending_debit'",
        [order1Id]
      )
    ).rows;
    assert(ledgerRows1.length === 1, "No duplicate ledger entries created on retry");

    // Check customer balance in Manage Customers
    const custDetailsAfter1 = await request(
      "GET",
      `/api/owner/customers/${customerId}/details`,
      null,
      ownerToken
    );
    assert(
      custDetailsAfter1.status === 200 &&
        Math.abs(parseFloat(custDetailsAfter1.body.balance) - orderTotal) < 0.01,
      "Customer balance equals single unpaid order total (no double-charge)"
    );

    // C5. Place Order 2, mark Delivered & Pending, then test partial + FIFO collection
    const custOrderRes2 = await request(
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
        payment_method: "cash",
      },
      customerToken
    );
    const order2Id = custOrderRes2.body.order.id;
    const dpRes2 = await request("POST", `/api/owner/orders/${order2Id}/deliver-pending`, {}, ownerToken);
    assert(dpRes2.status === 200, "Order 2 marked Delivered & Pending");

    // Partial collection: pay 1.5 * orderTotal (settles Order 1 in full, half of Order 2)
    const partialAmount = Math.round(orderTotal * 1.5 * 100) / 100;
    const idempCollectKey = "collect-test-" + Date.now();
    const collectPartialRes = await request(
      "POST",
      `/api/owner/customers/${customerId}/collect-payment`,
      { amount: partialAmount, payment_method: "cash", note: "Partial settlement" },
      ownerToken,
      { "Idempotency-Key": idempCollectKey }
    );
    assert(collectPartialRes.status === 200, "Partial payment collection succeeds");
    assert(
      Math.abs(parseFloat(collectPartialRes.body.new_balance) - (orderTotal * 2 - partialAmount)) < 0.02,
      "Balance updated accurately after partial FIFO payment"
    );
    assert(
      Array.isArray(collectPartialRes.body.allocations) &&
        collectPartialRes.body.allocations.some((a) => a.order_id === order1Id && a.settled === true),
      "FIFO allocation settled oldest Order 1 first"
    );

    // Retry same collection with same Idempotency-Key -> no double credit
    const collectRetry = await request(
      "POST",
      `/api/owner/customers/${customerId}/collect-payment`,
      { amount: partialAmount, payment_method: "cash" },
      ownerToken,
      { "Idempotency-Key": idempCollectKey }
    );
    assert(collectRetry.status === 200 && collectRetry.body.already_processed === true, "Duplicate collection retry prevented via Idempotency-Key");

    // Verify Order 1 is now 'paid' and Order 2 is still 'pending'
    const pay1After = (await db.query("SELECT payment_status FROM payments WHERE order_id = $1", [order1Id])).rows[0];
    const pay2After = (await db.query("SELECT payment_status FROM payments WHERE order_id = $1", [order2Id])).rows[0];
    assert(pay1After.payment_status === "paid", "Order 1 payment status updated to paid after FIFO settlement");
    assert(pay2After.payment_status === "pending", "Order 2 remains pending until remaining half is paid");

    // Check collected revenue reflects partialAmount
    const reportsAfterPartial = await request("GET", "/api/owner/reports/daily", null, ownerToken);
    const collectedAfterPartial = (reportsAfterPartial.body.reports || []).reduce(
      (sum, r) => sum + parseFloat(r.collected_sales || 0),
      0
    );
    assert(
      Math.abs(collectedAfterPartial - (collectedBefore + partialAmount)) < 0.05,
      "Daily report collected_sales increased accurately by partial collection amount"
    );

    // Full settlement of remaining balance
    const remainingDue = Math.round((orderTotal * 2 - partialAmount) * 100) / 100;
    const collectFullRes = await request(
      "POST",
      `/api/owner/customers/${customerId}/collect-payment`,
      { amount: remainingDue, payment_method: "upi", note: "Final settlement" },
      ownerToken
    );
    assert(collectFullRes.status === 200 && parseFloat(collectFullRes.body.new_balance) === 0, "Remaining balance fully settled to 0");
    const pay2Settled = (await db.query("SELECT payment_status FROM payments WHERE order_id = $1", [order2Id])).rows[0];
    assert(pay2Settled.payment_status === "paid", "Order 2 payment status updated to paid upon full settlement");

    // C6. Cancelled and already-paid orders rejected cleanly on deliver-pending
    const order3Res = await request(
      "POST",
      "/api/customer/orders",
      {
        items: [{ daily_menu_item_id: thaliItem.id, quantity: 1, adjustments: [] }],
        addons: [],
        delivery_address: { recipient_name: "Pooja", phone: "9876543212", address_line: "Home" },
        payment_method: "cash",
      },
      customerToken
    );
    const order3Id = order3Res.body.order.id;
    await request("POST", `/api/owner/orders/${order3Id}/cancel`, { reason: "Test cancel" }, ownerToken);
    const cancelledDP = await request("POST", `/api/owner/orders/${order3Id}/deliver-pending`, {}, ownerToken);
    assert(cancelledDP.status === 400, "Cancelled order cannot be marked Delivered & Pending (400)");

    const paidDP = await request("POST", `/api/owner/orders/${order1Id}/deliver-pending`, {}, ownerToken);
    assert(paidDP.status === 400, "Already settled & paid order rejected cleanly on deliver-pending (400)");

    // C7. Guest manual order Delivered & Pending succeeds safely
    const guestManual = await request(
      "POST",
      "/api/owner/orders/manual",
      {
        is_new_customer: true,
        guest_name: "WalkIn Guest Change10",
        guest_phone: "9988776655",
        items: [{ daily_menu_item_id: thaliItem.id, quantity: 1, adjustments: [] }],
        addons: [],
        payment_method: "cash",
      },
      ownerToken
    );
    assert(guestManual.status === 201, "Guest manual order created");
    const guestDP = await request("POST", `/api/owner/orders/${guestManual.body.order.id}/deliver-pending`, {}, ownerToken);
    assert(guestDP.status === 200 && guestDP.body.order.order_status === "delivered", "Guest manual order Delivered & Pending succeeds cleanly");

    // C8. Regression: normal Delivered & Paid COD flow still works
    const order4Res = await request(
      "POST",
      "/api/customer/orders",
      {
        items: [{ daily_menu_item_id: thaliItem.id, quantity: 1, adjustments: [] }],
        addons: [],
        delivery_address: { recipient_name: "Pooja", phone: "9876543212", address_line: "Home" },
        payment_method: "cash",
      },
      customerToken
    );
    const codPaidRes = await request("POST", `/api/owner/orders/${order4Res.body.order.id}/deliver-cod`, {}, ownerToken);
    assert(codPaidRes.status === 200 && codPaidRes.body.order.order_status === "delivered", "Regression check: Delivered & Paid COD still passes");

    console.log("==============================================");
    console.log(` Change 10 Results: ${passed} passed, ${failed} failed`);
    console.log("==============================================");
    process.exit(failed > 0 ? 1 : 0);
  } catch (err) {
    console.error("Change 10 test execution error:", err);
    process.exit(1);
  } finally {
    for (const f of createdFiles) {
      try {
        if (f && fs.existsSync(f)) fs.unlinkSync(f);
      } catch (_) {}
    }
  }
}

runChange10Tests();
