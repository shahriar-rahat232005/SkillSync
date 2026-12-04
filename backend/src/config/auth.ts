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

// Information required to generate an authentication token.
export interface AuthTokenPayload {
  userId: string;
  email: string;
}

// Information returned after successful JWT verification.
export interface VerifiedAuthTokenPayload
  extends AuthTokenPayload {
  exp: number;
}

// Generate a JWT token.
export function generateAuthToken(
  payload: AuthTokenPayload,
): string {
  return jwt.sign(payload, jwtSecret, {
    algorithm: "HS256",
    expiresIn: jwtExpiresIn as jwt.SignOptions["expiresIn"],
  });
}

// Verify a JWT token.
export function verifyAuthToken(
  token: string,
): VerifiedAuthTokenPayload {
  const decoded = jwt.verify(token, jwtSecret, {
    algorithms: ["HS256"],
  });

  if (
    typeof decoded === "string" ||
    typeof decoded.userId !== "string" ||
    !decoded.userId.trim() ||
    typeof decoded.email !== "string" ||
    !decoded.email.trim() ||
    typeof decoded.exp !== "number" ||
    !Number.isSafeInteger(decoded.exp) ||
    decoded.exp <= 0
  ) {
    throw new Error("Invalid authentication token");
  }

  return {
    userId: decoded.userId,
    email: decoded.email,
    exp: decoded.exp,
  };
}