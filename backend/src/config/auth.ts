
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

// Generate a JWT token.
export function generateAuthToken(
  payload: AuthTokenPayload,
): string {
  return jwt.sign(payload, jwtSecret, {
    expiresIn: jwtExpiresIn as jwt.SignOptions["expiresIn"],
  });
}

// Verify a JWT token.
export function verifyAuthToken(
  token: string,
): AuthTokenPayload {
  const decoded = jwt.verify(token, jwtSecret);

  if (
    typeof decoded === "string" ||
    typeof decoded.userId !== "string" ||
    typeof decoded.email !== "string"
  ) {
    throw new Error("Invalid authentication token");
  }

  return {
    userId: decoded.userId,
    email: decoded.email,
  };
}
