import "dotenv/config";

const isProduction =
  process.env.NODE_ENV === "production";

function getDatabaseVariable(
  name: string,
  localDefault?: string,
): string {
  const value = process.env[name];

  if (value !== undefined && value.length > 0) {
    return value;
  }

  if (!isProduction && localDefault !== undefined) {
    return localDefault;
  }

  throw new Error(
    `Required database environment variable ${name} is missing.`,
  );
}

const host = getDatabaseVariable(
  "DB_HOST",
  "127.0.0.1",
);

const port = Number(
  getDatabaseVariable("DB_PORT", "3307"),
);

const user = getDatabaseVariable(
  "DB_USER",
  "root",
);

const password = getDatabaseVariable(
  "DB_PASSWORD",
);

const database = getDatabaseVariable(
  "DB_NAME",
  "skillsync_db",
);

if (
  !Number.isInteger(port) ||
  port < 1 ||
  port > 65535
) {
  throw new Error("Invalid database port.");
}

const sslEnabled =
  isProduction ||
  process.env.DB_SSL === "true";

const sslCa = process.env.DB_SSL_CA
  ?.replace(/\\n/g, "\n")
  .trim();

export const databaseConfig = {
  host,
  port,
  user,
  password,
  database,
  sslEnabled,
  sslCa,
  isProduction,
};

export function getDatabaseUrl(): string {
  const url = new URL(
    "mysql://localhost",
  );

  url.hostname = host;
  url.port = String(port);
  url.username = user;
  url.password = password;
  url.pathname = `/${encodeURIComponent(database)}`;

  if (sslEnabled) {
    url.searchParams.set(
      "sslaccept",
      "strict",
    );
  }

  return url.toString();
}