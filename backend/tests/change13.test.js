const path = require("path");
const pkg = require("../package.json");

const origEnv = {
  GMAIL_USER: process.env.GMAIL_USER,
  GOOGLE_CLIENT_ID: process.env.GOOGLE_CLIENT_ID,
  GOOGLE_CLIENT_SECRET: process.env.GOOGLE_CLIENT_SECRET,
  GOOGLE_REDIRECT_URI: process.env.GOOGLE_REDIRECT_URI,
  GOOGLE_REFRESH_TOKEN: process.env.GOOGLE_REFRESH_TOKEN,
};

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
  console.log("\n=== Change 13 Gmail API (OAuth 2.0) Migration Tests ===\n");

  try {
    check(Boolean(pkg.dependencies?.googleapis), "package.json includes googleapis dependency");
    check(!pkg.dependencies?.nodemailer, "package.json does not include nodemailer");
    check(!pkg.dependencies?.resend, "package.json does not include resend");

    const MailService = require(path.join(__dirname, "../services/mailService"));

    // 1. Placeholders -> unconfigured
    process.env.GMAIL_USER = "dreamthali.info@gmail.com";
    process.env.GOOGLE_CLIENT_ID = "YOUR_GOOGLE_CLIENT_ID";
    process.env.GOOGLE_CLIENT_SECRET = "YOUR_GOOGLE_CLIENT_SECRET";
    process.env.GOOGLE_REDIRECT_URI = "YOUR_GOOGLE_REDIRECT_URI";
    process.env.GOOGLE_REFRESH_TOKEN = "YOUR_GOOGLE_REFRESH_TOKEN";
    check(MailService.isConfigured() === false, "isConfigured() returns false for placeholders");

    const diagUnconf = MailService.getDiagnosticSummary();
    check(
      diagUnconf.provider === "gmail_api" &&
        diagUnconf.configured === false &&
        diagUnconf.gmailUser === "dreamthali.info@gmail.com",
      "getDiagnosticSummary() reports gmail_api provider when unconfigured"
    );

    // 2. Non-placeholder values -> configured, and never leaks secrets
    process.env.GOOGLE_CLIENT_ID = "dummy-client-id.apps.googleusercontent.com";
    process.env.GOOGLE_CLIENT_SECRET = "dummy-client-secret-value";
    process.env.GOOGLE_REDIRECT_URI = "https://developers.google.com/oauthplayground";
    process.env.GOOGLE_REFRESH_TOKEN = "dummy-refresh-token-value";
    check(MailService.isConfigured() === true, "isConfigured() returns true when OAuth vars are set");

    const diagConf = MailService.getDiagnosticSummary();
    const diagJson = JSON.stringify(diagConf);
    check(
      diagConf.configured === true &&
        diagConf.clientIdConfigured === true &&
        diagConf.clientSecretConfigured === true &&
        diagConf.refreshTokenConfigured === true &&
        !diagJson.includes("dummy-client-secret-value") &&
        !diagJson.includes("dummy-refresh-token-value"),
      "getDiagnosticSummary() never leaks GOOGLE_CLIENT_SECRET or GOOGLE_REFRESH_TOKEN"
    );

    // 3. RFC 2822 Base64URL MIME message builder
    const raw = MailService.buildRawMimeMessage({
      from: '"Dream Thali" <dreamthali.info@gmail.com>',
      to: "customer@example.com",
      subject: "Dream Thali — Test Subject",
      text: "Plain body 123456",
      html: "<p>HTML body 123456</p>",
    });
    const decoded = Buffer.from(raw.replace(/-/g, "+").replace(/_/g, "/"), "base64").toString("utf8");
    check(
      !raw.includes("+") &&
        !raw.includes("/") &&
        !raw.includes("=") &&
        decoded.includes("From: \"Dream Thali\" <dreamthali.info@gmail.com>") &&
        decoded.includes("To: customer@example.com") &&
        decoded.includes("MIME-Version: 1.0") &&
        decoded.includes("<p>HTML body 123456</p>"),
      "buildRawMimeMessage() builds base64url-encoded RFC 2822 multipart email"
    );

    // 4. Error handling for invalid recipient and missing credentials
    let errRecipient = null;
    try {
      await MailService.sendMail({ to: "invalid", subject: "x", text: "x", html: "x" });
    } catch (e) {
      errRecipient = e;
    }
    check(Boolean(errRecipient), "sendMail() rejects invalid recipient email");

    process.env.GOOGLE_REFRESH_TOKEN = "";
    let errRefresh = null;
    try {
      await MailService.sendMail({ to: "user@example.com", subject: "x", text: "x", html: "x" });
    } catch (e) {
      errRefresh = e;
    }
    check(
      Boolean(errRefresh) && errRefresh.message.includes("GOOGLE_REFRESH_TOKEN"),
      "sendMail() rejects missing GOOGLE_REFRESH_TOKEN"
    );

    process.env.GOOGLE_CLIENT_SECRET = "";
    let errSecret = null;
    try {
      await MailService.sendMail({ to: "user@example.com", subject: "x", text: "x", html: "x" });
    } catch (e) {
      errSecret = e;
    }
    check(
      Boolean(errSecret) && errSecret.message.includes("GOOGLE_CLIENT_SECRET"),
      "sendMail() rejects missing GOOGLE_CLIENT_SECRET"
    );

    process.env.GOOGLE_CLIENT_ID = "";
    let errClientId = null;
    try {
      await MailService.sendMail({ to: "user@example.com", subject: "x", text: "x", html: "x" });
    } catch (e) {
      errClientId = e;
    }
    check(
      Boolean(errClientId) && errClientId.message.includes("GOOGLE_CLIENT_ID"),
      "sendMail() rejects missing GOOGLE_CLIENT_ID"
    );

    // 5. Template rendering via mock transport
    const captured = [];
    MailService.setTestTransport({
      sendMail: async (payload) => {
        captured.push(payload);
        return { messageId: "mock-gmail-msg-id" };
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
        captured[0].from.includes("dreamthali.info@gmail.com") &&
        captured[0].html.includes("123456") &&
        captured[1].html.includes("654321") &&
        captured[1].html.includes("/recovery"),
      "OTP templates render Dream Thali branding, sender, OTP, and /recovery link"
    );

    MailService.setTestTransport(null);
  } catch (err) {
    console.error("Unexpected error:", err);
    failed++;
  } finally {
    for (const [k, v] of Object.entries(origEnv)) {
      if (v === undefined) delete process.env[k];
      else process.env[k] = v;
    }

    console.log(`\n=== Results: ${passed} passed, ${failed} failed ===\n`);
    process.exit(failed > 0 ? 1 : 0);
  }
}

run();
