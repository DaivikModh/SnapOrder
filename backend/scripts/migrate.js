const fs = require("fs");
const path = require("path");
const { Client, Pool } = require("pg");
require("dotenv").config({ path: path.join(__dirname, "../.env") });

const dbConfig = {
  host: process.env.DB_HOST || "127.0.0.1",
  port: parseInt(process.env.DB_PORT || "5432", 10),
  user: process.env.DB_USER || "postgres",
  password: process.env.DB_PASSWORD || "999999",
};

const targetDbName = process.env.DB_NAME || "tiffin_db";

async function ensureDatabaseExists() {
  const rootClient = new Client({
    ...dbConfig,
    database: "postgres",
  });

  try {
    await rootClient.connect();
    const res = await rootClient.query(
      `SELECT 1 FROM pg_database WHERE datname = $1`,
      [targetDbName]
    );

    if (res.rowCount === 0) {
      console.log(`Database "${targetDbName}" does not exist. Creating...`);
      // Escape database name safely
      await rootClient.query(`CREATE DATABASE "${targetDbName}"`);
      console.log(`Database "${targetDbName}" created successfully.`);
    } else {
      console.log(`Database "${targetDbName}" already exists.`);
    }
  } catch (err) {
    console.error("Error creating database:", err);
    throw err;
  } finally {
    await rootClient.end();
  }
}

async function runMigrations() {
  const pool = new Pool({
    ...dbConfig,
    database: targetDbName,
  });

  const migrationsDir = path.resolve(
    __dirname,
    "../../tiffin_platform_v1_migrations_and_agents/tiffin_platform_v1/migrations"
  );

  console.log(`Looking for migrations in: ${migrationsDir}`);

  if (!fs.existsSync(migrationsDir)) {
    throw new Error(`Migrations directory not found at: ${migrationsDir}`);
  }

  const migrationFiles = fs
    .readdirSync(migrationsDir)
    .filter((f) => f.endsWith(".sql"))
    .sort();

  console.log(`Found ${migrationFiles.length} migration files to apply.`);

  const client = await pool.connect();
  try {
    for (const file of migrationFiles) {
      console.log(`Applying migration: ${file}...`);
      const filePath = path.join(migrationsDir, file);
      const sql = fs.readFileSync(filePath, "utf8");

      // Execute file contents (each migration file wraps its statements in BEGIN ... COMMIT)
      await client.query(sql);
      console.log(`✓ Migration ${file} applied successfully.`);
    }

    console.log("All migrations applied successfully!");
  } catch (err) {
    console.error("Error applying migrations:", err.message);
    throw err;
  } finally {
    client.release();
    await pool.end();
  }
}

async function main() {
  try {
    await ensureDatabaseExists();
    await runMigrations();
    console.log("Database setup and migrations finished successfully!");
    process.exit(0);
  } catch (err) {
    console.error("Migration setup failed:", err);
    process.exit(1);
  }
}

main();
