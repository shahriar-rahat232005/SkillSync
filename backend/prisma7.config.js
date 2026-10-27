"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
require("dotenv/config");
const config_1 = require("prisma/config");
const host = process.env.DB_HOST ?? "127.0.0.1";
const port = process.env.DB_PORT ?? "3307";
const user = process.env.DB_USER ?? "root";
const password = process.env.DB_PASSWORD;
const database = process.env.DB_NAME ?? "skillsync_db";
if (!password) {
    throw new Error("DB_PASSWORD is missing from the backend .env file");
}
const databaseUrl = `mysql://${encodeURIComponent(user)}:${encodeURIComponent(password)}` +
    `@${host}:${port}/${database}`;
exports.default = (0, config_1.defineConfig)({
    schema: "prisma/schema.prisma",
    migrations: {
        path: "prisma/migrations",
    },
    datasource: {
        url: databaseUrl,
    },
});
//# sourceMappingURL=prisma7.config.js.map