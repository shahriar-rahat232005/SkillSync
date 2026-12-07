import type { Socket } from "socket.io";

import { verifyAuthToken } from "../config/auth";
import { prisma } from "../lib/prisma";

// Create a socket authentication error with a machine-readable code.
function createSocketAuthError(
  message: string,
  code: string,
): Error & { data: { code: string } } {
  return Object.assign(new Error(message), {
    data: { code },
  });
}

// Authenticate incoming Socket.IO connections.
export async function authenticateSocket(
  socket: Socket,
  next: (err?: Error) => void,
): Promise<void> {
  // Retrieve the JWT from the socket handshake.
  const token = socket.handshake.auth?.token;

  if (typeof token !== "string" || !token.trim()) {
    next(
      createSocketAuthError(
        "Authentication token is required",
        "AUTH_TOKEN_REQUIRED",
      ),
    );

    return;
  }

  let payload: ReturnType<typeof verifyAuthToken>;

  // Validate the JWT separately from database operations.
  try {
    payload = verifyAuthToken(token.trim());
  } catch {
    next(
      createSocketAuthError(
        "Invalid or expired authentication token",
        "INVALID_AUTH_TOKEN",
      ),
    );

    return;
  }

  try {
    // Retrieve the current user information from the database.
    const user = await prisma.user.findUnique({
      where: {
        id: payload.userId,
      },
      select: {
        id: true,
        email: true,
        isEmailVerified: true,
        isSuspended: true,
      },
    });

    // Reject connections from deleted or nonexistent accounts.
    if (!user) {
      next(
        createSocketAuthError(
          "User account no longer exists",
          "USER_NOT_FOUND",
        ),
      );

      return;
    }

    // Reject connections from suspended accounts.
    if (user.isSuspended) {
      next(
        createSocketAuthError(
          "Your account has been suspended. Please contact an administrator.",
          "ACCOUNT_SUSPENDED",
        ),
      );

      return;
    }

    // Require email verification before allowing socket access.
    if (user.isEmailVerified !== true) {
      next(
        createSocketAuthError(
          "Please verify your email address to continue",
          "EMAIL_VERIFICATION_REQUIRED",
        ),
      );

      return;
    }

    // Convert the JWT expiration timestamp to milliseconds.
    const tokenExpiresAt = payload.exp * 1000;

    // Ensure the JWT did not expire during the database query.
    if (tokenExpiresAt <= Date.now()) {
      next(
        createSocketAuthError(
          "Authentication token has expired",
          "INVALID_AUTH_TOKEN",
        ),
      );

      return;
    }

    // Store authenticated user information.
    socket.data.userId = user.id;
    socket.data.userEmail = user.email;
    socket.data.isEmailVerified = user.isEmailVerified;
    socket.data.tokenExpiresAt = tokenExpiresAt;
  } catch (error) {
    console.error("Socket authentication database error:", error);

    next(
      createSocketAuthError(
        "Unable to authenticate user. Please try again.",
        "AUTHENTICATION_ERROR",
      ),
    );

    return;
  }

  // Allow the authenticated and verified socket connection.
  next();
}