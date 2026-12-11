const path = require("path");
const fs = require("fs");

const RELEASE_DIR = path.resolve(__dirname, "..", "release app");
const APK_FILENAME = "app-release.apk";
const APK_PATH = path.join(RELEASE_DIR, APK_FILENAME);

/**
 * Inspects the fixed release APK file without exposing filesystem paths.
 * Returns fs.Stats if the file exists and is a regular file, or null if absent.
 */
async function getApkStats() {
  try {
    const stats = await fs.promises.stat(APK_PATH);
    if (!stats.isFile()) {
      return null;
    }
    await fs.promises.access(APK_PATH, fs.constants.R_OK);
    return stats;
  } catch (err) {
    if (err && (err.code === "ENOENT" || err.code === "ENOTDIR")) {
      return null;
    }
    throw err;
  }
}

/**
 * Reads and validates an optional external APK release URL (e.g. GitHub Release asset).
 * Returns a normalized http/https URL string, or null if unset/invalid.
 */
function getConfiguredReleaseUrl() {
  const raw = String(process.env.APP_RELEASE_URL || "").trim();
  if (!raw) {
    return null;
  }
  try {
    const parsed = new URL(raw);
    if (parsed.protocol !== "https:" && parsed.protocol !== "http:") {
      return null;
    }
    return parsed.toString();
  } catch (_) {
    return null;
  }
}

/**
 * GET /api/app/version
 * Public endpoint returning availability and metadata for the latest APK release.
 */
exports.getAppVersion = async (req, res) => {
  try {
    const stats = await getApkStats();
    if (stats) {
      return res.status(200).json({
        success: true,
        available: true,
        fileName: APK_FILENAME,
        fileSize: stats.size,
        downloadUrl: "/api/app/download",
      });
    }

    const releaseUrl = getConfiguredReleaseUrl();
    if (releaseUrl) {
      return res.status(200).json({
        success: true,
        available: true,
        fileName: APK_FILENAME,
        downloadUrl: "/api/app/download",
      });
    }

    return res.status(200).json({
      success: true,
      available: false,
      message: "No app release is currently available.",
    });
  } catch (err) {
    console.error("Failed to check app release status:", err.code || err.message);
    return res.status(500).json({
      success: false,
      message: "Unable to check app release status.",
    });
  }
};

/**
 * GET /api/app/download
 * Public endpoint that streams the latest release APK directly to the client,
 * or redirects to APP_RELEASE_URL (e.g. a GitHub Release asset) when no local APK is present.
 */
exports.downloadApp = async (req, res) => {
  try {
    const stats = await getApkStats();
    if (!stats) {
      const releaseUrl = getConfiguredReleaseUrl();
      if (releaseUrl) {
        return res.redirect(302, releaseUrl);
      }

      return res.status(404).json({
        success: false,
        message: "The latest app release is currently unavailable.",
      });
    }

    res.setHeader("Content-Type", "application/vnd.android.package-archive");
    res.setHeader("Content-Disposition", `attachment; filename="${APK_FILENAME}"`);
    res.setHeader("Content-Length", stats.size);

    const stream = fs.createReadStream(APK_PATH);

    const cleanup = () => {
      if (!stream.destroyed) {
        stream.destroy();
      }
    };

    req.on("aborted", cleanup);
    res.on("close", () => {
      if (!res.writableEnded) {
        cleanup();
      }
    });

    stream.on("error", (err) => {
      console.error("Error streaming app release:", err.code || err.message);
      cleanup();
      if (!res.headersSent) {
        return res.status(500).json({
          success: false,
          message: "Failed to download the latest app release.",
        });
      }
      if (!res.destroyed) {
        res.destroy();
      }
    });

    stream.pipe(res);
  } catch (err) {
    console.error("Failed to initiate app download:", err.code || err.message);
    if (!res.headersSent) {
      return res.status(500).json({
        success: false,
        message: "Failed to download the latest app release.",
      });
    }
  }
};
