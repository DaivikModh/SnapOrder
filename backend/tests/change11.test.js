process.env.PORT = "3003";

const http = require("http");
const bcrypt = require("bcrypt");
const app = require("../server");
const db = require("../config/db");
const MailService = require("../services/mailService");

const TEST_PORT = 3003;

function request(method, reqPath, body = null, token = null) {
  return new Promise((resolve, reject) => {
    const postData = body ? JSON.stringify(body) : "";
    const headers = { "Content-Type": "application/json" };
    if (token) headers["Authorization"] = `Bearer ${token}`;
    if (body) headers["Content-Length"] = Buffer.byteLength(postData);

    const req = http.request(
      { hostname: "localhost", port: TEST_PORT, path: reqPath, method, headers },
      (res) => {
        let data = "";
        res.on("data", (chunk) => (data += chunk));
        res.on("end", () => {
          try {
            resolve({ status: res.statusCode, body: data ? JSON.parse(data) : {}, raw: data });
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

let passed = 0;
let failed = 0;

function assert(condition, testName, extra = "") {
  if (condition) {
    console.log(`  ✅ PASS: ${testName}`);
    passed++;
  } else {
    console.error(`  ❌ FAIL: ${testName}${extra ? ` (${extra})` : ""}`);
    failed++;
  }
}

function extractOtpFromText(text) {
  const match = String(text || "").match(/\b(\d{6})\b/);
  return match ? match[1] : null;
}

async function runTests() {
  const ts = Date.now().toString().slice(-6);
  const createdUserIds = [];
  const createdRestaurantIds = [];
  const sentEmails = [];
  let shouldFailMail = false;

  MailService.setTestTransport({
    sendMail: async (mailOptions) => {
      if (shouldFailMail) {
        throw new Error("Simulated SMTP failure");
      }
      sentEmails.push(mailOptions);
      return { messageId: `mock-${Date.now()}` };
    },
  });

  try {
    console.log("\n=== Change 11 Backend Tests (Isolated, Non-Destructive) ===\n");

    // 1. Migration 017 Schema Verification
    const colCheck = await db.query(`
      SELECT column_name
      FROM information_schema.columns
      WHERE table_name = 'users'
        AND column_name IN (
          'email_verified_at',
          'token_version',
          'password_reset_otp_hash',
          'password_reset_otp_expires_at',
          'password_reset_otp_attempts',
          'password_reset_last_sent_at',
          'email_verification_otp_hash',
          'email_verification_otp_expires_at',
          'email_verification_otp_attempts',
          'email_verification_pending_email'
        )
    `);
    assert(colCheck.rows.length === 10, "Migration 017 added all 10 expected columns to users");

    const idxCheck = await db.query(`
      SELECT indexname
      FROM pg_indexes
      WHERE tablename = 'users' AND indexname = 'idx_users_email_lower_unique'
    `);
    assert(idxCheck.rows.length === 1, "Migration 017 created partial unique index idx_users_email_lower_unique");

    // 2. Public Recovery Page & Test Email Endpoint
    const recoveryPageRes = await request("GET", "/recovery");
    assert(
      recoveryPageRes.status === 200 && String(recoveryPageRes.raw).includes("Dream Thali"),
      "GET /recovery serves Dream Thali recovery HTML page"
    );

    const testEmailBad = await request("GET", "/api/test-email?email=invalid");
    assert(testEmailBad.status === 400, "GET /api/test-email rejects invalid email query param (400)");

    sentEmails.length = 0;
    const testEmailOk = await request("GET", `/api/test-email?email=probe_${ts}@example.com`);
    assert(
      testEmailOk.status === 200 &&
        testEmailOk.body.success === true &&
        sentEmails.length === 1,
      "GET /api/test-email sends test email to URL query parameter"
    );

    // 3. Required & Unique Email on Registration
    const custPhone = `9911${ts}`;
    const custEmail = `c11_cust_${ts}@example.com`;
    const regNoEmail = await request("POST", "/api/auth/register", {
      name: "No Email Customer",
      phone: custPhone,
      password: "password123",
    });
    assert(regNoEmail.status === 400, "Customer registration without email is rejected (400)");

    const regBadEmail = await request("POST", "/api/auth/register", {
      name: "Bad Email Customer",
      phone: custPhone,
      email: "not-an-email",
      password: "password123",
    });
    assert(regBadEmail.status === 400, "Customer registration with invalid email is rejected (400)");

    const regCustOk = await request("POST", "/api/auth/register", {
      name: "C11 Customer",
      phone: custPhone,
      email: custEmail,
      password: "password123",
    });
    assert(
      regCustOk.status === 201 &&
        regCustOk.body.user?.email === custEmail &&
        Boolean(regCustOk.body.user?.email_verified_at),
      "Customer registration with valid email succeeds (201) and auto-verifies email"
    );
    const custUserId = regCustOk.body.user?.id;
    let custToken = regCustOk.body.token;
    if (custUserId) createdUserIds.push(custUserId);

    const regDupEmail = await request("POST", "/api/auth/register", {
      name: "Dup Email Customer",
      phone: `9912${ts}`,
      email: custEmail.toUpperCase(),
      password: "password123",
    });
    assert(regDupEmail.status === 409, "Case-insensitive duplicate email registration is rejected (409)");

    // Owner registration without email -> 400; with email -> 201
    const ownerPhone = `9921${ts}`;
    const ownerEmail = `c11_owner_${ts}@example.com`;
    const regOwnerNoEmail = await request("POST", "/api/auth/register-owner", {
      name: "No Email Owner",
      phone: ownerPhone,
      password: "ownerpass123",
      restaurant_name: `C11 Kitchen ${ts}`,
      restaurant_phone: ownerPhone,
    });
    assert(regOwnerNoEmail.status === 400, "Owner registration without email is rejected (400)");

    const regOwnerOk = await request("POST", "/api/auth/register-owner", {
      name: "C11 Owner",
      phone: ownerPhone,
      email: ownerEmail,
      password: "ownerpass123",
      restaurant_name: `C11 Kitchen ${ts}`,
      restaurant_phone: ownerPhone,
      restaurant_address: "101 Test Street",
    });
    assert(
      regOwnerOk.status === 201 &&
        regOwnerOk.body.user?.email === ownerEmail &&
        Boolean(regOwnerOk.body.user?.email_verified_at),
      "Owner registration with valid email succeeds (201) and auto-verifies email"
    );
    const ownerUserId = regOwnerOk.body.user?.id;
    let ownerToken = regOwnerOk.body.token;
    const restId = regOwnerOk.body.restaurant?.id;
    if (ownerUserId) createdUserIds.push(ownerUserId);
    if (restId) createdRestaurantIds.push(restId);

    // 4. Legacy NULL-email Login & Edit Profile Email Verification Flow
    const legacyPhone = `9931${ts}`;
    const legacyHash = await bcrypt.hash("legacy123", 10);
    const legacyInsert = await db.query(
      `INSERT INTO users (name, phone, email, password_hash, role, is_active)
       VALUES ($1, $2, NULL, $3, 'customer', true)
       RETURNING id`,
      ["Legacy Null Email User", legacyPhone, legacyHash]
    );
    const legacyUserId = legacyInsert.rows[0].id;
    createdUserIds.push(legacyUserId);

    const legacyLogin = await request("POST", "/api/auth/login", {
      phone: legacyPhone,
      password: "legacy123",
    });
    assert(
      legacyLogin.status === 200 && legacyLogin.body.user?.email === null,
      "Legacy user with NULL email can still log in"
    );
    const legacyToken = legacyLogin.body.token;

    // Send verification OTP to add email in Edit Profile
    const legacyTargetEmail = `c11_legacy_${ts}@example.com`;
    sentEmails.length = 0;
    const sendVerifyRes = await request(
      "POST",
      "/api/auth/email/send-otp",
      { email: legacyTargetEmail },
      legacyToken
    );
    assert(sendVerifyRes.status === 200 && sentEmails.length === 1, "Edit Profile sends 6-digit email verification OTP");
    const verifyOtp = extractOtpFromText(sentEmails[0].text);
    assert(Boolean(verifyOtp), "Extracted 6-digit email verification OTP from email body");

    // Check raw OTP is NOT stored in DB
    const legacyDbRow = await db.query(
      "SELECT email_verification_otp_hash FROM users WHERE id = $1",
      [legacyUserId]
    );
    assert(
      legacyDbRow.rows[0].email_verification_otp_hash &&
        legacyDbRow.rows[0].email_verification_otp_hash !== verifyOtp,
      "Email verification OTP is stored hashed, not plaintext"
    );

    const badVerifyRes = await request(
      "POST",
      "/api/auth/email/verify-otp",
      { email: legacyTargetEmail, otp: "000000" },
      legacyToken
    );
    assert(badVerifyRes.status === 400, "Wrong email verification OTP is rejected (400)");

    const okVerifyRes = await request(
      "POST",
      "/api/auth/email/verify-otp",
      { email: legacyTargetEmail, otp: verifyOtp },
      legacyToken
    );
    assert(
      okVerifyRes.status === 200 &&
        okVerifyRes.body.user?.email === legacyTargetEmail &&
        Boolean(okVerifyRes.body.user?.email_verified_at),
      "Valid OTP verifies email and sets email_verified_at"
    );

    // 5. Forgot Password & Reset Password Flow
    // 5a. Non-existent email -> generic 200, no email sent
    sentEmails.length = 0;
    const forgotUnknown = await request("POST", "/api/auth/forgot-password", {
      email: `nobody_${ts}@example.com`,
    });
    assert(
      forgotUnknown.status === 200 && sentEmails.length === 0,
      "Forgot password for unknown email returns generic 200 without sending mail"
    );

    // 5b. Unverified email -> generic 200, no email sent
    const unverifiedPhone = `9932${ts}`;
    const unverifiedEmail = `c11_unverified_${ts}@example.com`;
    const unverifiedInsert = await db.query(
      `INSERT INTO users (name, phone, email, email_verified_at, password_hash, role, is_active)
       VALUES ($1, $2, $3, NULL, $4, 'customer', true)
       RETURNING id`,
      ["Unverified User", unverifiedPhone, unverifiedEmail, legacyHash]
    );
    createdUserIds.push(unverifiedInsert.rows[0].id);

    const forgotUnverified = await request("POST", "/api/auth/forgot-password", {
      email: unverifiedEmail,
    });
    assert(
      forgotUnverified.status === 200 && sentEmails.length === 0,
      "Forgot password for unverified email does not send OTP"
    );

    // 5c. Mail failure rollback
    shouldFailMail = true;
    const forgotMailFail = await request("POST", "/api/auth/forgot-password", {
      email: custEmail,
    });
    shouldFailMail = false;
    const afterFailDb = await db.query(
      "SELECT password_reset_otp_hash FROM users WHERE id = $1",
      [custUserId]
    );
    assert(
      forgotMailFail.status >= 500 && afterFailDb.rows[0].password_reset_otp_hash === null,
      "Mail delivery failure returns 5xx and rolls back password_reset_otp_hash to NULL"
    );

    // 5d. Successful OTP send + 60s cooldown
    sentEmails.length = 0;
    const forgotOk = await request("POST", "/api/auth/forgot-password", { email: custEmail });
    assert(forgotOk.status === 200 && sentEmails.length === 1, "Forgot password sends 6-digit OTP to verified email");
    const resetOtp1 = extractOtpFromText(sentEmails[0].text);
    assert(Boolean(resetOtp1), "Extracted 6-digit password reset OTP");

    const resetDbBefore = await db.query(
      "SELECT password_reset_otp_hash FROM users WHERE id = $1",
      [custUserId]
    );
    assert(
      resetDbBefore.rows[0].password_reset_otp_hash &&
        resetDbBefore.rows[0].password_reset_otp_hash !== resetOtp1,
      "Password reset OTP is stored hashed, not plaintext"
    );

    const forgotCooldown = await request("POST", "/api/auth/forgot-password", { email: custEmail });
    assert(
      forgotCooldown.status === 200 && sentEmails.length === 1,
      "60s resend cooldown prevents duplicate OTP email"
    );

    // 5e. Max attempts lockout (5 wrong attempts)
    for (let i = 0; i < 5; i++) {
      await request("POST", "/api/auth/reset-password", {
        email: custEmail,
        otp: "999999",
        new_password: "newpassword123",
      });
    }
    const afterLockout = await request("POST", "/api/auth/reset-password", {
      email: custEmail,
      otp: resetOtp1,
      new_password: "newpassword123",
    });
    assert(afterLockout.status === 400, "Valid OTP is rejected after 5 failed attempts");

    // 5f. Expired OTP check
    await db.query(
      `UPDATE users SET password_reset_last_sent_at = NOW() - INTERVAL '2 minutes' WHERE id = $1`,
      [custUserId]
    );
    sentEmails.length = 0;
    await request("POST", "/api/auth/forgot-password", { email: custEmail });
    const resetOtp2 = extractOtpFromText(sentEmails[0].text);
    await db.query(
      `UPDATE users SET password_reset_otp_expires_at = NOW() - INTERVAL '1 minute' WHERE id = $1`,
      [custUserId]
    );
    const expiredRes = await request("POST", "/api/auth/reset-password", {
      email: custEmail,
      otp: resetOtp2,
      new_password: "newpassword123",
    });
    assert(expiredRes.status === 400, "Expired password reset OTP is rejected (400)");

    // 5g. Fresh valid OTP -> Reset password, clear OTP columns to NULL, revoke sessions, audit
    await db.query(
      `UPDATE users SET password_reset_last_sent_at = NOW() - INTERVAL '2 minutes' WHERE id = $1`,
      [custUserId]
    );
    sentEmails.length = 0;
    await request("POST", "/api/auth/forgot-password", { email: custEmail });
    const resetOtp3 = extractOtpFromText(sentEmails[0].text);

    const resetOk = await request("POST", "/api/auth/reset-password", {
      email: custEmail,
      otp: resetOtp3,
      new_password: "newpassword123",
    });
    assert(resetOk.status === 200, "Reset password succeeds with valid OTP");

    const resetDbAfter = await db.query(
      `SELECT password_reset_otp_hash, password_reset_otp_expires_at,
              password_reset_otp_attempts, password_reset_last_sent_at, token_version
       FROM users WHERE id = $1`,
      [custUserId]
    );
    const rowAfter = resetDbAfter.rows[0];
    assert(
      rowAfter.password_reset_otp_hash === null &&
        rowAfter.password_reset_otp_expires_at === null &&
        rowAfter.password_reset_otp_attempts === 0 &&
        rowAfter.password_reset_last_sent_at === null &&
        rowAfter.token_version >= 1,
      "Password reset clears OTP columns to NULL and increments token_version"
    );

    const revokedCustRes = await request("GET", "/api/auth/me", null, custToken);
    assert(revokedCustRes.status === 401, "Old customer JWT is revoked after password reset (401)");

    const newLoginRes = await request("POST", "/api/auth/login", {
      phone: custPhone,
      password: "newpassword123",
    });
    assert(newLoginRes.status === 200, "Customer can log in with new password after reset");

    // 6. Admin Edit Restaurant & Owner + Reset Owner Password
    const adminPhone = `9941${ts}`;
    const adminHash = await bcrypt.hash("adminpass123", 10);
    const adminInsert = await db.query(
      `INSERT INTO users (name, phone, email, email_verified_at, password_hash, role, is_active)
       VALUES ($1, $2, $3, NOW(), $4, 'admin', true)
       RETURNING id`,
      ["Temp C11 Admin", adminPhone, `c11_admin_${ts}@example.com`, adminHash]
    );
    const tempAdminId = adminInsert.rows[0].id;
    createdUserIds.push(tempAdminId);

    const adminLoginRes = await request("POST", "/api/auth/login", {
      phone: adminPhone,
      password: "adminpass123",
    });
    const adminToken = adminLoginRes.body.token;
    assert(adminLoginRes.status === 200 && Boolean(adminToken), "Temp admin logs in");

    const updatedOwnerEmail = `c11_owner_updated_${ts}@example.com`;
    const adminEditRes = await request(
      "PUT",
      `/api/admin/restaurants/${restId}`,
      {
        name: `C11 Kitchen Edited ${ts}`,
        address: "202 Edited Avenue",
        contact_phone: ownerPhone,
        approval_status: "approved",
        auto_upi_verification_enabled: false,
        owner_name: "C11 Owner Edited",
        owner_phone: ownerPhone,
        owner_email: updatedOwnerEmail,
      },
      adminToken
    );
    assert(
      adminEditRes.status === 200 &&
        adminEditRes.body.restaurant?.name === `C11 Kitchen Edited ${ts}` &&
        adminEditRes.body.restaurant?.owner_email === updatedOwnerEmail,
      "Admin can edit restaurant and owner details"
    );

    const adminResetOwnerRes = await request(
      "POST",
      `/api/admin/restaurants/${restId}/reset-owner-password`,
      { new_password: "ownernewpass123" },
      adminToken
    );
    assert(adminResetOwnerRes.status === 200, "Admin can reset owner password without old password");

    const revokedOwnerRes = await request("GET", "/api/auth/me", null, ownerToken);
    assert(revokedOwnerRes.status === 401, "Old owner JWT is revoked after admin password reset (401)");

    const ownerNewLogin = await request("POST", "/api/auth/login", {
      phone: ownerPhone,
      password: "ownernewpass123",
    });
    assert(ownerNewLogin.status === 200, "Owner can log in with admin-reset password");
    ownerToken = ownerNewLogin.body.token;

    // 7. Owner Edit Staff + Reset Staff Password + Cross-Restaurant Isolation
    const staffPhone = `9951${ts}`;
    const staffEmail = `c11_staff_${ts}@example.com`;
    const createStaffNoEmail = await request(
      "POST",
      "/api/owner/staff",
      {
        name: "No Email Staff",
        phone: staffPhone,
        password: "staffpass123",
        role: "rider",
      },
      ownerToken
    );
    assert(createStaffNoEmail.status === 400, "Create staff without email is rejected (400)");

    const createStaffOk = await request(
      "POST",
      "/api/owner/staff",
      {
        name: "C11 Rider",
        phone: staffPhone,
        email: staffEmail,
        password: "staffpass123",
        role: "rider",
      },
      ownerToken
    );
    assert(
      createStaffOk.status === 201 && createStaffOk.body.staff?.email === staffEmail,
      "Owner creates staff with required email (201)"
    );
    const staffId = createStaffOk.body.staff?.id;
    const staffUserId = createStaffOk.body.staff?.user_id || staffId;
    if (staffUserId) createdUserIds.push(staffUserId);

    const staffLogin1 = await request("POST", "/api/auth/login", {
      phone: staffPhone,
      password: "staffpass123",
    });
    const staffToken1 = staffLogin1.body.token;
    assert(staffLogin1.status === 200, "Staff logs in with initial password");

    const updatedStaffEmail = `c11_staff_edited_${ts}@example.com`;
    const editStaffRes = await request(
      "PUT",
      `/api/owner/staff/${staffId}`,
      {
        name: "C11 Manager Edited",
        phone: staffPhone,
        email: updatedStaffEmail,
        role: "manager",
      },
      ownerToken
    );
    const staffListRes = await request("GET", "/api/owner/staff", null, ownerToken);
    const editedStaffRow = (staffListRes.body.staff || []).find((s) => s.id === staffId);
    assert(
      editStaffRes.status === 200 &&
        editedStaffRow?.role === "manager" &&
        editedStaffRow?.email === updatedStaffEmail,
      "Owner edits staff name, phone, email, and role"
    );

    const resetStaffRes = await request(
      "POST",
      `/api/owner/staff/${staffId}/reset-password`,
      { new_password: "staffnewpass123" },
      ownerToken
    );
    assert(resetStaffRes.status === 200, "Owner resets staff password without old password");

    const revokedStaffRes = await request("GET", "/api/auth/me", null, staffToken1);
    assert(revokedStaffRes.status === 401, "Old staff JWT is revoked after owner password reset (401)");

    const staffLogin2 = await request("POST", "/api/auth/login", {
      phone: staffPhone,
      password: "staffnewpass123",
    });
    assert(staffLogin2.status === 200, "Staff logs in with owner-reset password");

    // Cross-restaurant isolation check
    const otherOwnerPhone = `9961${ts}`;
    const otherOwnerReg = await request("POST", "/api/auth/register-owner", {
      name: "Other Owner",
      phone: otherOwnerPhone,
      email: `c11_other_owner_${ts}@example.com`,
      password: "otherpass123",
      restaurant_name: `Other Kitchen ${ts}`,
      restaurant_phone: otherOwnerPhone,
    });
    if (otherOwnerReg.body.user?.id) createdUserIds.push(otherOwnerReg.body.user.id);
    if (otherOwnerReg.body.restaurant?.id) createdRestaurantIds.push(otherOwnerReg.body.restaurant.id);
    const otherOwnerToken = otherOwnerReg.body.token;

    const crossEditRes = await request(
      "PUT",
      `/api/owner/staff/${staffId}`,
      { name: "Hacked" },
      otherOwnerToken
    );
    const crossResetRes = await request(
      "POST",
      `/api/owner/staff/${staffId}/reset-password`,
      { new_password: "hacked123" },
      otherOwnerToken
    );
    assert(
      crossEditRes.status === 404 && crossResetRes.status === 404,
      "Cross-restaurant staff edit and password reset are blocked (404)"
    );

    // Verify audit_events created for password resets
    const auditCheck = await db.query(
      `SELECT event_type FROM audit_events WHERE actor_user_id = ANY($1::int[]) OR (entity_type = 'user' AND entity_id = ANY($1::int[]))`,
      [createdUserIds]
    );
    const eventTypes = auditCheck.rows.map((r) => r.event_type);
    assert(
      eventTypes.includes("password_reset_via_otp") &&
        eventTypes.includes("admin_reset_owner_password") &&
        eventTypes.includes("owner_reset_staff_password"),
      "Audit events recorded for OTP reset, admin owner reset, and owner staff reset"
    );
  } catch (err) {
    console.error("Test runner error:", err);
    failed++;
  } finally {
    MailService.setTestTransport(null);

    // Clean up ONLY temporary test records created during this run (plus any aborted c11_* runs with id > 5)
    try {
      const extraUsers = await db.query(
        "SELECT id FROM users WHERE id > 5 AND email LIKE 'c11_%@example.com'"
      );
      for (const r of extraUsers.rows) {
        if (!createdUserIds.includes(r.id)) createdUserIds.push(r.id);
      }
      if (createdUserIds.length > 0) {
        const extraRest = await db.query(
          "SELECT id FROM restaurants WHERE owner_id = ANY($1::int[])",
          [createdUserIds]
        );
        for (const r of extraRest.rows) {
          if (!createdRestaurantIds.includes(r.id)) createdRestaurantIds.push(r.id);
        }
        await db.query(
          `DELETE FROM audit_events WHERE actor_user_id = ANY($1::int[]) OR (entity_type = 'user' AND entity_id = ANY($1::int[]))`,
          [createdUserIds]
        );
        await db.query(`DELETE FROM notifications WHERE user_id = ANY($1::int[])`, [
          createdUserIds,
        ]);
        await db.query(`DELETE FROM customer_profiles WHERE user_id = ANY($1::int[])`, [
          createdUserIds,
        ]);
        await db.query(`DELETE FROM restaurant_staff WHERE user_id = ANY($1::int[])`, [
          createdUserIds,
        ]);
      }
      if (createdRestaurantIds.length > 0) {
        await db.query(`DELETE FROM restaurant_staff WHERE restaurant_id = ANY($1::int[])`, [
          createdRestaurantIds,
        ]);
        await db.query(`DELETE FROM audit_events WHERE restaurant_id = ANY($1::int[])`, [
          createdRestaurantIds,
        ]);
        await db.query(`DELETE FROM restaurants WHERE id = ANY($1::int[])`, [
          createdRestaurantIds,
        ]);
      }
      if (createdUserIds.length > 0) {
        await db.query(`DELETE FROM users WHERE id = ANY($1::int[])`, [createdUserIds]);
      }
      const existingUsers = await db.query(
        "SELECT id FROM users WHERE id <= 5 ORDER BY id ASC"
      );
      console.log(
        `\n  Preserved live DB users (id <= 5): [${existingUsers.rows.map((r) => r.id).join(", ")}]`
      );
    } catch (cleanupErr) {
      console.error("Cleanup error:", cleanupErr);
    }

    await db.pool.end();
    console.log(`\n=== Results: ${passed} passed, ${failed} failed ===\n`);
    process.exit(failed > 0 ? 1 : 0);
  }
}

runTests();
