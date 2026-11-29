const { Pool, types } = require("pg");
const dns = require("dns");
const path = require("path");
require("dotenv").config({ path: path.join(__dirname, "../.env") });

// Prefer IPv4 for DNS resolution to prevent ENETUNREACH on platforms without outbound IPv6 (e.g. Render)
if (dns.setDefaultResultOrder) {
  dns.setDefaultResultOrder("ipv4first");
}

// Parse numeric types to float for JSON output
types.setTypeParser(1700, (val) => (val === null ? null : parseFloat(val)));

// Parse BIGINT (OID 20) as integer for JSON output
types.setTypeParser(20, (val) => (val === null ? null : parseInt(val, 10)));

// Parse DATE (OID 1082) as raw YYYY-MM-DD string directly instead of converting to JS Date (which shifts due to timezone)
types.setTypeParser(1082, (val) => val);

const isRemoteDb =
  process.env.DB_SSL === "true" ||
  (process.env.DB_HOST);

const poolConfig = process.env.DATABASE_URL
  ? {
      connectionString: process.env.DATABASE_URL,
      ssl: process.env.DB_SSL === "false" ? false : { rejectUnauthorized: false },
    }
  : {
      host: process.env.DB_HOST,
      port: parseInt(process.env.DB_PORT, 10),
      user: process.env.DB_USER,
      password: process.env.DB_PASSWORD,
      database: process.env.DB_NAME,
      ssl: isRemoteDb ? { rejectUnauthorized: false } : false,
    };

const pool = new Pool({
  ...poolConfig,
  max: 20,
  idleTimeoutMillis: 30000,
});

pool.on("error", (err) => {
  console.error("Unexpected error on idle PostgreSQL client", err);
});

module.exports = {
  pool,
  query: (text, params) => pool.query(text, params),
  getClient: () => pool.connect(),
};