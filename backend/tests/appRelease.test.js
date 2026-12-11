const http = require("http");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

// Use an isolated port so tests never collide with a running dev server
process.env.PORT = process.env.TEST_APP_PORT || "3499";

const app = require("../server");

const RELEASE_DIR = path.resolve(__dirname, "..", "release app");
const APK_PATH = path.join(RELEASE_DIR, "app-release.apk");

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

function httpGet(urlPath) {
  return new Promise((resolve, reject) => {
    const req = http.get(
      {
        hostname: "localhost",
        port: Number(process.env.PORT),
        path: urlPath,
      },
      (res) => {
        const chunks = [];
        res.on("data", (chunk) => chunks.push(chunk));
        res.on("end", () => {
          const buffer = Buffer.concat(chunks);
          let json = null;
          try {
            json = JSON.parse(buffer.toString("utf8"));
          } catch (_) {}
          resolve({
            status: res.statusCode,
            headers: res.headers,
            buffer,
            json,
          });
        });
      }
    );
    req.on("error", reject);
  });
}

async function run() {
  console.log("\n=== Public APK Download & Version Endpoint Tests ===\n");

  const origReleaseUrl = process.env.APP_RELEASE_URL;
  delete process.env.APP_RELEASE_URL;

  const hadExistingApk = fs.existsSync(APK_PATH);
  const backupPath = `${APK_PATH}.test-backup`;
  if (hadExistingApk) {
    fs.renameSync(APK_PATH, backupPath);
  }

  try {
    // 1. Existing API health check still works
    const healthRes = await httpGet("/api/health");
    check(
      healthRes.status === 200 && healthRes.json?.status === "healthy",
      "Existing /api/health endpoint continues working"
    );

    // 2. Missing APK: /api/app/version reports unavailable
    const versionMissing = await httpGet("/api/app/version");
    check(
      versionMissing.status === 200 &&
        versionMissing.json?.success === true &&
        versionMissing.json?.available === false &&
        versionMissing.json?.message === "No app release is currently available.",
      "GET /api/app/version reports unavailable when APK is missing"
    );

    // 3. Missing APK: /api/app/download returns 404 without leaking paths
    const downloadMissing = await httpGet("/api/app/download");
    const missingBodyStr = downloadMissing.buffer.toString("utf8");
    check(
      downloadMissing.status === 404 &&
        downloadMissing.json?.success === false &&
        downloadMissing.json?.message === "The latest app release is currently unavailable." &&
        !missingBodyStr.includes(RELEASE_DIR) &&
        !missingBodyStr.includes("SnapOrder"),
      "GET /api/app/download returns 404 without exposing server paths when APK is missing"
    );

    // 3b. Missing local APK + valid APP_RELEASE_URL -> redirects & reports available
    process.env.APP_RELEASE_URL = "https://github.com/example/snaporder/releases/download/v1.0.0/app-release.apk";
    const versionRemote = await httpGet("/api/app/version");
    check(
      versionRemote.status === 200 &&
        versionRemote.json?.success === true &&
        versionRemote.json?.available === true &&
        versionRemote.json?.fileName === "app-release.apk" &&
        versionRemote.json?.downloadUrl === "/api/app/download",
      "GET /api/app/version reports available when APP_RELEASE_URL is set"
    );

    const downloadRemote = await httpGet("/api/app/download");
    check(
      downloadRemote.status === 302 &&
        downloadRemote.headers["location"] === process.env.APP_RELEASE_URL,
      "GET /api/app/download redirects (302) to APP_RELEASE_URL when local APK is missing"
    );

    // 3c. Invalid APP_RELEASE_URL is ignored safely
    process.env.APP_RELEASE_URL = "javascript:alert(1)";
    const downloadInvalidUrl = await httpGet("/api/app/download");
    check(
      downloadInvalidUrl.status === 404,
      "GET /api/app/download rejects non-http(s) APP_RELEASE_URL and returns 404"
    );
    delete process.env.APP_RELEASE_URL;

    // 4. Create a dummy 2MB APK file to verify streaming, headers, and integrity
    const sampleSize = 2 * 1024 * 1024;
    const sampleBytes = crypto.randomBytes(sampleSize);
    fs.writeFileSync(APK_PATH, sampleBytes);

    // Spy on fs.createReadStream vs fs.readFile / fs.promises.readFile
    let createReadStreamCalled = false;
    let readFileCalled = false;
    const origCreateReadStream = fs.createReadStream;
    const origReadFile = fs.readFile;
    const origPromisesReadFile = fs.promises.readFile;

    fs.createReadStream = function (...args) {
      createReadStreamCalled = true;
      return origCreateReadStream.apply(this, args);
    };
    fs.readFile = function (...args) {
      readFileCalled = true;
      return origReadFile.apply(this, args);
    };
    fs.promises.readFile = function (...args) {
      readFileCalled = true;
      return origPromisesReadFile.apply(this, args);
    };

    try {
      // 5. Available APK: /api/app/version
      const versionAvail = await httpGet("/api/app/version");
      check(
        versionAvail.status === 200 &&
          versionAvail.json?.success === true &&
          versionAvail.json?.available === true &&
          versionAvail.json?.fileName === "app-release.apk" &&
          versionAvail.json?.fileSize === sampleSize &&
          versionAvail.json?.downloadUrl === "/api/app/download" &&
          versionAvail.json?.version === undefined,
        "GET /api/app/version reports available APK metadata without inventing version"
      );

      // 6. Available APK: /api/app/download without auth
      const downloadOk = await httpGet("/api/app/download");
      check(
        downloadOk.status === 200 &&
          downloadOk.headers["content-type"] === "application/vnd.android.package-archive" &&
          downloadOk.headers["content-disposition"] === 'attachment; filename="app-release.apk"' &&
          Number(downloadOk.headers["content-length"]) === sampleSize &&
          Buffer.compare(downloadOk.buffer, sampleBytes) === 0,
        "GET /api/app/download streams exact APK with required headers and no auth"
      );

      check(
        createReadStreamCalled === true && readFileCalled === false,
        "Download streams APK via fs.createReadStream instead of reading entire file into memory"
      );

      // 7. Query parameter / path traversal attempt cannot serve another file
      const traversalAttempt = await httpGet("/api/app/download?file=../../.env&path=../server.js");
      check(
        traversalAttempt.status === 200 &&
          Buffer.compare(traversalAttempt.buffer, sampleBytes) === 0,
        "Query/path parameters are ignored and only fixed app-release.apk is served"
      );
    } finally {
      fs.createReadStream = origCreateReadStream;
      fs.readFile = origReadFile;
      fs.promises.readFile = origPromisesReadFile;
    }
  } finally {
    if (origReleaseUrl !== undefined) {
      process.env.APP_RELEASE_URL = origReleaseUrl;
    } else {
      delete process.env.APP_RELEASE_URL;
    }
    // Clean up test APK and restore any pre-existing APK
    if (fs.existsSync(APK_PATH)) {
      fs.unlinkSync(APK_PATH);
    }
    if (hadExistingApk && fs.existsSync(backupPath)) {
      fs.renameSync(backupPath, APK_PATH);
    }
  }

  console.log(`\n=== Results: ${passed} passed, ${failed} failed ===\n`);
  process.exit(failed > 0 ? 1 : 0);
}

run().catch((err) => {
  console.error("Test suite error:", err);
  process.exit(1);
});
