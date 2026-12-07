import "dotenv/config";

import { PrismaMariaDb } from "@prisma/adapter-mariadb";

import { PrismaClient } from "../generated/prisma/client";

import { databaseConfig } from "../config/database";

const {
  host,
  port,
  user,
  password,
  database,
  sslEnabled,
  sslCa,
} = databaseConfig;

const adapter = new PrismaMariaDb({
  host,
  port,
  user,
  password,
  database,

  connectionLimit: 5,

  connectTimeout: 30000,

  acquireTimeout: 60000,

  allowPublicKeyRetrieval: !sslEnabled,

  ...(sslEnabled
    ? {
        ssl: {
          rejectUnauthorized: true,

          ...(sslCa
            ? { ca: sslCa }
            : {}),
        },
      }
    : {}),
});

export const prisma = new PrismaClient({
  adapter,
});