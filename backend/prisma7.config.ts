
import "dotenv/config";
import { defineConfig } from "prisma/config";

const host = process.env.DB_HOST ?? "127.0.0.1";
const port = process.env.DB_PORT ?? "3307";
const user = process.env.DB_USER ?? "root";
const password = process.env.DB_PASSWORD;
const database = process.env.DB_NAME ?? "skillsync_db";

if (!password) {
  throw new Error("DB_PASSWORD is missing from the backend .env file");
}

const databaseUrl =
  `mysql://${encodeURIComponent(user)}:${encodeURIComponent(password)}` +
  `@${host}:${port}/${database}`;

export default defineConfig({
  schema: "prisma/schema.prisma",
  migrations: {
    path: "prisma/migrations",
  },
  datasource: {
    url: databaseUrl,
  },
});
