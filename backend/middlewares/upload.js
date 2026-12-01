const multer = require("multer");
const path = require("path");
const fs = require("fs");

const MAX_IMAGE_SIZE_BYTES = 5 * 1024 * 1024; // 5 MB
const ALLOWED_MIME_TYPES = new Set([
  "image/jpeg",
  "image/jpg",
  "image/png",
  "image/webp",
  "application/octet-stream",
]);
const ALLOWED_EXTENSIONS = new Set([".jpg", ".jpeg", ".png", ".webp"]);

function ensureUploadDir(subDir) {
  const uploadDir = path.join(__dirname, "../uploads", subDir);
  if (!fs.existsSync(uploadDir)) {
    fs.mkdirSync(uploadDir, { recursive: true });
  }
  return uploadDir;
}

/**
 * Inspects file header magic bytes to verify actual image content (JPEG, PNG, WebP).
 * Returns detected MIME type or null if invalid.
 */
function detectImageMagicType(filePath) {
  let fd;
  try {
    fd = fs.openSync(filePath, "r");
    const buffer = Buffer.alloc(12);
    const bytesRead = fs.readSync(fd, buffer, 0, 12, 0);
    if (bytesRead < 3) return null;

    // JPEG: FF D8 FF
    if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
      return "image/jpeg";
    }

    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (
      bytesRead >= 8 &&
      buffer[0] === 0x89 &&
      buffer[1] === 0x50 &&
      buffer[2] === 0x4e &&
      buffer[3] === 0x47 &&
      buffer[4] === 0x0d &&
      buffer[5] === 0x0a &&
      buffer[6] === 0x1a &&
      buffer[7] === 0x0a
    ) {
      return "image/png";
    }

    // WebP: "RIFF" .... "WEBP"
    if (
      bytesRead >= 12 &&
      buffer.toString("ascii", 0, 4) === "RIFF" &&
      buffer.toString("ascii", 8, 12) === "WEBP"
    ) {
      return "image/webp";
    }

    return null;
  } catch (_) {
    return null;
  } finally {
    if (fd !== undefined) {
      try {
        fs.closeSync(fd);
      } catch (_) {}
    }
  }
}

function safeUnlinkDiskPath(diskPath) {
  if (!diskPath) return;
  try {
    if (fs.existsSync(diskPath)) {
      fs.unlinkSync(diskPath);
    }
  } catch (_) {}
}

/**
 * Deletes an uploaded /uploads/... file from disk only if no database record still references it.
 */
async function safeDeleteUploadIfUnreferenced(db, urlPath) {
  if (!urlPath || typeof urlPath !== "string" || !urlPath.startsWith("/uploads/")) {
    return;
  }

  try {
    const refCheck = await db.query(
      `SELECT 1 FROM users WHERE avatar_url = $1
       UNION ALL
       SELECT 1 FROM restaurants WHERE photo_url = $1 OR logo_url = $1
       UNION ALL
       SELECT 1 FROM food_items WHERE photo_url = $1
       LIMIT 1`,
      [urlPath]
    );

    if (refCheck.rowCount === 0) {
      const normalizedRel = urlPath.replace(/^\/+/, "");
      const uploadsRoot = path.resolve(__dirname, "..", "uploads");
      const fullPath = path.resolve(__dirname, "..", normalizedRel);
      if (fullPath.startsWith(uploadsRoot + path.sep)) {
        safeUnlinkDiskPath(fullPath);
      }
    }
  } catch (err) {
    console.error("safeDeleteUploadIfUnreferenced error:", err);
  }
}

function buildFileFilter() {
  return (req, file, cb) => {
    const mime = (file.mimetype || "").toLowerCase();
    const ext = path.extname(file.originalname || "").toLowerCase();

    if (mime === "application/octet-stream") {
      // Only allow octet-stream through preliminary filter if extension looks like an image or is omitted;
      // actual magic bytes will still be strictly enforced after write.
      if (ext && !ALLOWED_EXTENSIONS.has(ext)) {
        return cb(new Error("Invalid file type. Only JPEG, PNG, and WebP images are allowed."));
      }
      return cb(null, true);
    }

    if (ALLOWED_MIME_TYPES.has(mime)) {
      return cb(null, true);
    }
    return cb(new Error("Invalid file type. Only JPEG, PNG, and WebP images are allowed."));
  };
}

function createUploader(subDir) {
  const uploadDir = ensureUploadDir(subDir);

  const storage = multer.diskStorage({
    destination: (req, file, cb) => {
      cb(null, uploadDir);
    },
    filename: (req, file, cb) => {
      const uniqueSuffix = Date.now() + "-" + Math.round(Math.random() * 1e9);
      const rawExt = path.extname(file.originalname || "").toLowerCase();
      const ext = ALLOWED_EXTENSIONS.has(rawExt) ? rawExt : ".jpg";
      cb(null, `${uniqueSuffix}${ext}`);
    },
  });

  return multer({
    storage,
    limits: { fileSize: MAX_IMAGE_SIZE_BYTES },
    fileFilter: buildFileFilter(),
  });
}

function createRegistrationUploader() {
  const avatarsDir = ensureUploadDir("avatars");
  const restaurantsDir = ensureUploadDir("restaurants");

  const storage = multer.diskStorage({
    destination: (req, file, cb) => {
      if (file.fieldname === "restaurant_photo") {
        cb(null, restaurantsDir);
      } else {
        cb(null, avatarsDir);
      }
    },
    filename: (req, file, cb) => {
      const uniqueSuffix = Date.now() + "-" + Math.round(Math.random() * 1e9);
      const rawExt = path.extname(file.originalname || "").toLowerCase();
      const ext = ALLOWED_EXTENSIONS.has(rawExt) ? rawExt : ".jpg";
      cb(null, `${uniqueSuffix}${ext}`);
    },
  });

  return multer({
    storage,
    limits: { fileSize: MAX_IMAGE_SIZE_BYTES },
    fileFilter: buildFileFilter(),
  });
}

/**
 * Validates all uploaded Multer files on req (`req.file` and `req.files`) using magic bytes.
 * Returns null if valid, or an error string (and removes invalid files).
 */
function validateRequestImages(req) {
  const files = [];
  if (req.file) files.push(req.file);
  if (req.files) {
    if (Array.isArray(req.files)) {
      files.push(...req.files);
    } else {
      for (const arr of Object.values(req.files)) {
        if (Array.isArray(arr)) files.push(...arr);
      }
    }
  }

  for (const f of files) {
    const detected = detectImageMagicType(f.path);
    if (!detected) {
      // Remove all uploaded files from this failed request
      for (const cleanupFile of files) {
        safeUnlinkDiskPath(cleanupFile.path);
      }
      return "Invalid image file content. Only JPEG, PNG, and WebP images are allowed.";
    }
  }
  return null;
}

function formatMulterError(err) {
  if (!err) return "Upload failed";
  if (err.code === "LIMIT_FILE_SIZE") {
    return "Image is too large. Maximum allowed size is 5 MB.";
  }
  return err.message || "Invalid image upload";
}

/**
 * Wraps a single-file Multer middleware with size/MIME error handling and magic-byte validation.
 */
function handleSingleImageUpload(uploader, fieldName, handler) {
  return (req, res) => {
    uploader.single(fieldName)(req, res, (err) => {
      if (err) {
        return res.status(400).json({ success: false, message: formatMulterError(err) });
      }
      const magicErr = validateRequestImages(req);
      if (magicErr) {
        return res.status(400).json({ success: false, message: magicErr });
      }
      return handler(req, res);
    });
  };
}

const avatarUpload = createUploader("avatars");
const dishUpload = createUploader("dishes");
const restaurantUpload = createUploader("restaurants");
const registrationUpload = createRegistrationUploader();

module.exports = {
  MAX_IMAGE_SIZE_BYTES,
  avatarUpload,
  dishUpload,
  restaurantUpload,
  registrationUpload,
  detectImageMagicType,
  validateRequestImages,
  formatMulterError,
  handleSingleImageUpload,
  safeUnlinkDiskPath,
  safeDeleteUploadIfUnreferenced,
};
