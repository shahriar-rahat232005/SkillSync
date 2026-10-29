
import jwt from "jsonwebtoken";

const jwtSecret: string = (() => {
  const secret = process.env.JWT_SECRET;

  if (!secret) {
    throw new Error(
      "JWT_SECRET is missing from the environment variables",
    );
  }

  return secret;
})();

const jwtExpiresIn = process.env.JWT_EXPIRES_IN || "1h";

export interface AuthTokenPayload {
  userId: string;
  email: string;
}

export function generateAuthToken(
  payload: AuthTokenPayload,
): string {
  return jwt.sign(payload, jwtSecret, {
    expiresIn: jwtExpiresIn as jwt.SignOptions["expiresIn"],
  });
}
