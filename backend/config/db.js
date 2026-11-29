const { Pool, types } = require("pg");
const path = require("path");
require("dotenv").config({ path: path.join(__dirname, "../.env") });

// Parse numeric types to float for JSON output
types.setTypeParser(1700, (val) => (val === null ? null : parseFloat(val)));

// Parse BIGINT (OID 20) as integer for JSON output
types.setTypeParser(20, (val) => (val === null ? null : parseInt(val, 10)));

// Parse DATE (OID 1082) as raw YYYY-MM-DD string directly instead of converting to JS Date (which shifts due to timezone)
types.setTypeParser(1082, (val) => val);

const pool = new Pool({
  host: process.env.DB_HOST || "127.0.0.1",
  port: parseInt(process.env.DB_PORT || "5432", 10),
  user: process.env.DB_USER || "postgres",
  password: process.env.DB_PASSWORD || "999999",
  database: process.env.DB_NAME || "tiffin_db",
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
