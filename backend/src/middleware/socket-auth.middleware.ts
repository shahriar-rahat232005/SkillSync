import type { Socket } from "socket.io";
import { verifyAuthToken } from "../config/auth";
import { prisma } from "../lib/prisma";

export async function authenticateSocket(
  socket: Socket,
  next: (err?: Error) => void,
): Promise<void> {
  try {
    // Retrieve the JWT from the socket handshake.
    const token = socket.handshake.auth.token;

    if (typeof token !== "string" || !token.trim()) {
      next(new Error("Authentication token is required"));
      return;
    }

    // Verify the JWT using the existing authentication system.
    const payload = verifyAuthToken(token);

    // Check whether the user still exists.
    const user = await prisma.user.findUnique({
      where: { id: payload.userId },
      select: { id: true },
    });

    if (!user) {
      next(new Error("User account no longer exists"));
      return;
    }

    // Store authenticated user information.
    socket.data.userId = user.id;
    socket.data.userEmail = payload.email;

    // Allow the socket connection.
    next();
  } catch {
    next(new Error("Invalid or expired authentication token"));
  }
}