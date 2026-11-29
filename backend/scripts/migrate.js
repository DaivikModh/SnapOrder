const fs = require("fs");
const path = require("path");
const { Client, Pool } = require("pg");
require("dotenv").config({ path: path.join(__dirname, "../.env") });

const isRemoteDb =
  process.env.DB_SSL === "true" ||
  (process.env.DB_HOST &&
    process.env.DB_HOST !== "127.0.0.1" &&
    process.env.DB_HOST !== "localhost");

const dbConfig = {
  host: process.env.DB_HOST || "127.0.0.1",
  port: parseInt(process.env.DB_PORT || "5432", 10),
  user: process.env.DB_USER || "postgres",
  password: process.env.DB_PASSWORD || "999999",
  ssl: isRemoteDb ? { rejectUnauthorized: false } : false,
};

const targetDbName = process.env.DB_NAME || "tiffin_db";

async function ensureDatabaseExists() {
  if (isRemoteDb) {
    console.log(`Connecting to remote database "${targetDbName}". Skipping CREATE DATABASE check.`);
    return;
  }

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
    await client.query(`
      CREATE TABLE IF NOT EXISTS schema_migrations (
        id SERIAL PRIMARY KEY,
        migration_name VARCHAR(255) NOT NULL UNIQUE,
        applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    `);

    // Check if initial tables exist
    const hasUsersTable = await client.query(
      `SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'users'`
    );

    const appliedRows = await client.query(`SELECT migration_name FROM schema_migrations`);
    const appliedSet = new Set(appliedRows.rows.map((r) => r.migration_name));

    // If migrations table was just created but database already had prior schema, backfill 001-009
    if (appliedSet.size === 0 && hasUsersTable.rowCount > 0) {
      for (const file of migrationFiles) {
        if (file < "010") {
          await client.query(
            `INSERT INTO schema_migrations (migration_name) VALUES ($1) ON CONFLICT DO NOTHING`,
            [file]
          );
          appliedSet.add(file);
        }
      }
    }

    for (const file of migrationFiles) {
      if (appliedSet.has(file)) {
        console.log(`- Migration ${file} already applied.`);
        continue;
      }

      console.log(`Applying migration: ${file}...`);
      const filePath = path.join(migrationsDir, file);
      const sql = fs.readFileSync(filePath, "utf8");

      // Execute file contents (each migration file wraps its statements in BEGIN ... COMMIT)
      await client.query(sql);
      await client.query(
        `INSERT INTO schema_migrations (migration_name) VALUES ($1) ON CONFLICT DO NOTHING`,
        [file]
      );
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
