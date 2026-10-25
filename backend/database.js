// create the database first in the pgAdmin name it bug-tracker

const { Client } = require("pg");
require("dotenv").config();

async function setupDB() {
  const appclient = new Client({
    host: process.env.DB_HOST,
    port: process.env.DB_PORT,
    user: process.env.DB_USERNAME,
    password: process.env.DB_PASSWORD,
    database: process.env.DB_DATABASE,
  });

  try {
    await appclient.connect();

    console.log(`Connected to "${appclient.database}".`);

    // USERS
    const createUsersQuery = `
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                username VARCHAR(100) NOT NULL UNIQUE,
                email VARCHAR(255) NOT NULL UNIQUE,
                role VARCHAR(50) NOT NULL,
                password VARCHAR(255) NOT NULL,
                token VARCHAR(255) NULL,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            );
        `;

    // PROJECTS
    const createProjectsQuery = `
            CREATE TABLE IF NOT EXISTS projects (
                id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                project_name VARCHAR(255) NOT NULL,
                description TEXT NULL,
                owner INTEGER NULL,

                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

                CONSTRAINT fk_projects_owner
                    FOREIGN KEY (owner)
                    REFERENCES users(id)
                    ON DELETE SET NULL
                    ON UPDATE CASCADE
            );
        `;

    // BUGS
    const createBugsQuery = `
            CREATE TABLE IF NOT EXISTS bugs (
                id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                title VARCHAR(255) NOT NULL,
                description TEXT NULL,
                incharge INTEGER NULL,
                project_id INTEGER NOT NULL,
                status VARCHAR(50) NOT NULL DEFAULT 'open',
                file VARCHAR(500) NULL,

                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

                CONSTRAINT fk_bugs_incharge
                    FOREIGN KEY (incharge)
                    REFERENCES users(id)
                    ON DELETE SET NULL
                    ON UPDATE CASCADE,

                CONSTRAINT fk_bugs_project
                    FOREIGN KEY (project_id)
                    REFERENCES projects(id)
                    ON DELETE CASCADE
                    ON UPDATE CASCADE
            );
        `;

    // TASKS
    const createTasksQuery = `
            CREATE TABLE IF NOT EXISTS tasks (
                id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                title VARCHAR(255) NOT NULL,
                description TEXT NULL,
                assigned_to INTEGER NULL,
                assigned_by INTEGER NULL,
                status VARCHAR(50) NOT NULL DEFAULT 'pending',
                file VARCHAR(500) NULL,

                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

                CONSTRAINT fk_tasks_assigned_to
                    FOREIGN KEY (assigned_to)
                    REFERENCES users(id)
                    ON DELETE SET NULL
                    ON UPDATE CASCADE,

                CONSTRAINT fk_tasks_assigned_by
                    FOREIGN KEY (assigned_by)
                    REFERENCES users(id)
                    ON DELETE SET NULL
                    ON UPDATE CASCADE
            );
        `;

    // BUGS <-> TASKS
    const createBugsTasksQuery = `
            CREATE TABLE IF NOT EXISTS bugs_tasks (
                id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                bug_id INTEGER NOT NULL,
                task_id INTEGER NULL,

                CONSTRAINT fk_bugs_tasks_bug
                    FOREIGN KEY (bug_id)
                    REFERENCES bugs(id)
                    ON DELETE CASCADE
                    ON UPDATE CASCADE,

                CONSTRAINT fk_bugs_tasks_task
                    FOREIGN KEY (task_id)
                    REFERENCES tasks(id)
                    ON DELETE SET NULL
                    ON UPDATE CASCADE,

                CONSTRAINT unique_bug_task
                    UNIQUE (bug_id, task_id)
            );
        `;

    // RELATED FILES
    const createRelatedQuery = `
            CREATE TABLE IF NOT EXISTS related_files (
                id INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
                filename VARCHAR(255) NOT NULL,
                filetype VARCHAR(100) NULL,
                "for" VARCHAR(100) NULL,
                module VARCHAR(100) NULL,
                added_by INTEGER NULL,

                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

                CONSTRAINT fk_related_files_user
                    FOREIGN KEY (added_by)
                    REFERENCES users(id)
                    ON DELETE SET NULL
                    ON UPDATE CASCADE
            );
        `;

    // Create tables in dependency order
    await appclient.query(createUsersQuery);
    await appclient.query(createProjectsQuery);
    await appclient.query(createBugsQuery);
    await appclient.query(createTasksQuery);
    await appclient.query(createBugsTasksQuery);
    await appclient.query(createRelatedQuery);

    console.log("All tables created successfully!");
  } catch (err) {
    console.error("Error setting up database:", err.message);
  } finally {
    await appclient.end();
  }
}

setupDB();
