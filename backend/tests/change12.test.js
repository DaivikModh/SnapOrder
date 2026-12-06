const assert = require("assert");
const path = require("path");
const pkg = require("../package.json");

// Save original env
const origKey = process.env.RESEND_API_KEY;
const origFrom = process.env.MAIL_FROM;

let passed = 0;
let failed = 0;

function check(cond, name) {
  if (cond) {
    console.log(`  ✅ PASS: ${name}`);
    passed++;
  } else {
    console.error(`  ❌ FAIL: ${name}`);
    failed++;
  }
}

async function run() {
  console.log("\n=== Change 12 Resend Email Migration Tests ===\n");

  try {
    check(Boolean(pkg.dependencies?.resend), "package.json includes resend dependency");
    check(!pkg.dependencies?.nodemailer, "package.json no longer includes nodemailer");

    const MailService = require(path.join(__dirname, "../services/mailService"));

    // 1. Placeholder / missing env checks
    process.env.RESEND_API_KEY = "re_your_api_key_here";
    process.env.MAIL_FROM = "Dream Thali <no-reply@your-verified-domain.com>";
    check(MailService.isConfigured() === false, "isConfigured() returns false for placeholders");

    const diagUnconfigured = MailService.getDiagnosticSummary();
    check(
      diagUnconfigured.provider === "resend" &&
        diagUnconfigured.configured === false &&
        !("apiKey" in diagUnconfigured),
      "getDiagnosticSummary() reports resend provider without exposing API key"
    );

    // 2. Configured env check
    process.env.RESEND_API_KEY = "re_test_dummy_value_only";
    process.env.MAIL_FROM = "Dream Thali <noreply@dreamthali.com>";
    check(MailService.isConfigured() === true, "isConfigured() returns true when env vars are set");

    const diagConfigured = MailService.getDiagnosticSummary();
    check(
      diagConfigured.configured === true &&
        diagConfigured.apiKeyConfigured === true &&
        diagConfigured.fromConfigured === true &&
        !JSON.stringify(diagConfigured).includes("re_test_dummy_value_only"),
      "getDiagnosticSummary() never leaks RESEND_API_KEY"
    );

    // 3. Invalid recipient rejection
    let invalidRecipientErr = null;
    try {
      await MailService.sendMail({
        to: "bad-email",
        subject: "Test",
        text: "Test",
        html: "<p>Test</p>",
      });
    } catch (e) {
      invalidRecipientErr = e;
    }
    check(Boolean(invalidRecipientErr), "sendMail() rejects invalid recipient email");

    // 4. Missing API key rejection
    process.env.RESEND_API_KEY = "";
    let missingKeyErr = null;
    try {
      await MailService.sendMail({
        to: "user@example.com",
        subject: "Test",
        text: "Test",
        html: "<p>Test</p>",
      });
    } catch (e) {
      missingKeyErr = e;
    }
    check(
      Boolean(missingKeyErr) && missingKeyErr.message.includes("Resend API key"),
      "sendMail() throws clear error when RESEND_API_KEY is missing"
    );

    // 5. Mock transport check for templates
    process.env.RESEND_API_KEY = "re_test_dummy_value_only";
    const captured = [];
    MailService.setTestTransport({
      sendMail: async (payload) => {
        captured.push(payload);
        return { messageId: "mock-resend-id" };
      },
    });

    await MailService.sendEmailVerificationOtp({
      to: "user@example.com",
      userName: "Aarav",
      otp: "123456",
      expiryMinutes: 10,
    });
    await MailService.sendPasswordResetOtp({
      to: "user@example.com",
      userName: "Aarav",
      otp: "654321",
      expiryMinutes: 10,
    });

    check(
      captured.length === 2 &&
        captured[0].html.includes("123456") &&
        captured[0].html.includes("Dream Thali") &&
        captured[1].html.includes("654321") &&
        captured[1].html.includes("/recovery"),
      "Verification & password reset templates render Dream Thali branding, OTP, and /recovery link"
    );

    MailService.setTestTransport(null);
  } catch (err) {
    console.error("Unexpected error:", err);
    failed++;
  } finally {
    if (origKey === undefined) delete process.env.RESEND_API_KEY;
    else process.env.RESEND_API_KEY = origKey;

    if (origFrom === undefined) delete process.env.MAIL_FROM;
    else process.env.MAIL_FROM = origFrom;

    console.log(`\n=== Results: ${passed} passed, ${failed} failed ===\n`);
    process.exit(failed > 0 ? 1 : 0);
  }
}

run();
