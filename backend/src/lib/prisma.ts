
import "dotenv/config";
import { PrismaMariaDb } from "@prisma/adapter-mariadb";
import { PrismaClient } from "../generated/prisma/client";

const host = process.env.DB_HOST ?? "127.0.0.1";
const port = Number(process.env.DB_PORT ?? "3307");
const user = process.env.DB_USER ?? "root";
const password = process.env.DB_PASSWORD;
const database = process.env.DB_NAME ?? "skillsync_db";

if (!password) {
  throw new Error("DB_PASSWORD is missing from the backend .env file");
}

const adapter = new PrismaMariaDb({
  host,
  port,
  user,
  password,
  database,
  connectionLimit: 5,

  // Allow MySQL RSA public key retrieval during authentication.
  allowPublicKeyRetrieval: true,
});

export const prisma = new PrismaClient({ adapter });
