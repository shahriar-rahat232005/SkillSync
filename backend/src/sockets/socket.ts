import type { Server as HttpServer } from "node:http";
import { Server, type Socket } from "socket.io";
import { isAllowedOrigin } from "../config/cors";

import { prisma } from "../lib/prisma";
import { authenticateSocket } from "../middleware/socket-auth.middleware";
import { registerProjectSocket } from "./project.socket";

let io: Server | null = null;

// Maximum safe delay supported by Node.js timers.
const MAX_TIMER_DELAY = 2_147_483_647;

// Generate a consistent room name for each authenticated user.
export function getUserRoom(userId: string): string {
  return `user:${userId}`;
}

// Notify and disconnect an unauthorized socket.
function endSocketSession(
  socket: Socket,
  code: string,
  message: string,
): void {
  if (!socket.connected) {
    return;
  }

  socket.data.isInitialized = false;

  socket.emit("auth:session-ended", {
    code,
    message,
  });

  socket.disconnect(true);
}

// Schedule automatic disconnection when the JWT expires.
function scheduleTokenExpiration(socket: Socket): void {
  const tokenExpiresAt = socket.data.tokenExpiresAt;

  if (
    typeof tokenExpiresAt !== "number" ||
    !Number.isFinite(tokenExpiresAt)
  ) {
    endSocketSession(
      socket,
      "INVALID_AUTH_TOKEN",
      "Your session is no longer authorized.",
    );

    return;
  }

  let expirationTimer: ReturnType<typeof setTimeout> | null =
    null;

  // Remove the expiration timer when the socket disconnects.
  socket.once("disconnect", () => {
    if (expirationTimer !== null) {
      clearTimeout(expirationTimer);
      expirationTimer = null;
    }
  });

  function checkExpiration(): void {
    if (!socket.connected) {
      return;
    }

    const remainingTime = tokenExpiresAt - Date.now();

    if (remainingTime <= 0) {
      endSocketSession(
        socket,
        "TOKEN_EXPIRED",
        "Your session has expired. Please sign in again.",
      );

      return;
    }

    expirationTimer = setTimeout(
      checkExpiration,
      Math.min(remainingTime, MAX_TIMER_DELAY),
    );

    expirationTimer.unref();
  }

  checkExpiration();
}

// Initialize and revalidate an authenticated connection.
async function initializeAuthenticatedConnection(
  socket: Socket,
  userId: string,
): Promise<boolean> {
  try {
    // Join the private user room before rechecking authorization.
    // This allows administrative suspension to disconnect sockets
    // even while connection initialization is in progress.
    const userRoom = getUserRoom(userId);

    await socket.join(userRoom);

    if (!socket.connected) {
      await socket.leave(userRoom);
      return false;
    }

    // Retrieve the latest authorization information.
    const user = await prisma.user.findUnique({
      where: {
        id: userId,
      },
      select: {
        id: true,
        email: true,
        isEmailVerified: true,
        isSuspended: true,
      },
    });

    // The socket may have been disconnected during the query.
    if (!socket.connected) {
      return false;
    }

    // Reject deleted or nonexistent accounts.
    if (!user) {
      endSocketSession(
        socket,
        "USER_NOT_FOUND",
        "User account no longer exists.",
      );

      return false;
    }

    // Reject suspended accounts.
    if (user.isSuspended) {
      endSocketSession(
        socket,
        "ACCOUNT_SUSPENDED",
        "Your account has been suspended.",
      );

      return false;
    }

    // Reject accounts whose email is no longer verified.
    if (user.isEmailVerified !== true) {
      endSocketSession(
        socket,
        "EMAIL_VERIFICATION_REQUIRED",
        "Please verify your email address to continue.",
      );

      return false;
    }

    // Detect email changes during connection initialization.
    if (user.email !== socket.data.userEmail) {
      endSocketSession(
        socket,
        "SESSION_REVOKED",
        "Your account information has changed. Please reconnect.",
      );

      return false;
    }

    // Ensure the JWT is still valid.
    const tokenExpiresAt = socket.data.tokenExpiresAt;

    if (
      typeof tokenExpiresAt !== "number" ||
      !Number.isFinite(tokenExpiresAt)
    ) {
      endSocketSession(
        socket,
        "INVALID_AUTH_TOKEN",
        "Your session is no longer authorized.",
      );

      return false;
    }

    if (tokenExpiresAt <= Date.now()) {
      endSocketSession(
        socket,
        "TOKEN_EXPIRED",
        "Your session has expired. Please sign in again.",
      );

      return false;
    }

    // Mark the connection as successfully initialized.
    socket.data.isEmailVerified = true;
    socket.data.isInitialized = true;

    console.log(`Socket connected: ${socket.id}`);
    console.log(`Authenticated user: ${userId}`);

    return true;
  } catch (error) {
    console.error(
      "Failed to initialize authenticated socket:",
      error,
    );

    endSocketSession(
      socket,
      "AUTHENTICATION_ERROR",
      "Unable to initialize your session. Please try again.",
    );

    return false;
  }
}

// Initialize the Socket.IO server.
export function initializeSocket(
  httpServer: HttpServer,
): Server {
  if (io) {
    return io;
  }

  io = new Server(httpServer, {
    cors: {
      origin(origin, callback) {
        callback(null, isAllowedOrigin(origin));
      },
      methods: ["GET", "POST"],
      credentials: true,
    },

    allowRequest(request, callback) {
      callback(
        null,
        isAllowedOrigin(request.headers.origin),
      );
    },
  });

  // Authenticate incoming socket connections.
  io.use(authenticateSocket);

  // Handle authenticated and verified connections.
  io.on("connection", (socket) => {
    const userId = socket.data.userId;

    if (
      typeof userId !== "string" ||
      !userId.trim() ||
      socket.data.isEmailVerified !== true
    ) {
      socket.disconnect(true);
      return;
    }

    socket.data.isInitialized = false;

    // Handle disconnections.
    socket.on("disconnect", (reason) => {
      socket.data.isInitialized = false;

      console.log(
        `Socket disconnected: ${socket.id} (${reason})`,
      );
    });

    // Automatically disconnect the socket when its JWT expires.
    scheduleTokenExpiration(socket);

    if (!socket.connected) {
      return;
    }

    // Start connection initialization and authorization recheck.
    const initialization =
      initializeAuthenticatedConnection(socket, userId);

    // Wait for initialization before processing incoming events.
    socket.use((_packet, next) => {
      void initialization
        .then((initialized) => {
          if (
            !initialized ||
            !socket.connected ||
            socket.data.isInitialized !== true
          ) {
            next(new Error("Socket session is not authorized"));
            return;
          }

          const tokenExpiresAt = socket.data.tokenExpiresAt;

          if (
            typeof tokenExpiresAt !== "number" ||
            !Number.isFinite(tokenExpiresAt) ||
            tokenExpiresAt <= Date.now()
          ) {
            endSocketSession(
              socket,
              "TOKEN_EXPIRED",
              "Your session has expired. Please sign in again.",
            );

            next(new Error("Authentication token has expired"));
            return;
          }

          next();
        })
        .catch((error: unknown) => {
          console.error(
            "Socket event authorization failed:",
            error,
          );

          endSocketSession(
            socket,
            "AUTHENTICATION_ERROR",
            "Unable to authorize your session.",
          );

          next(new Error("Socket authorization failed"));
        });
    });

    // Handle socket middleware errors.
    socket.on("error", (error) => {
      console.error(
        `Socket error (${socket.id}):`,
        error,
      );
    });

    // Register project events immediately so early join requests
    // can wait for initialization instead of being lost.
    registerProjectSocket(socket);
  });

  return io;
}

// Retrieve the initialized Socket.IO server.
export function getIO(): Server {
  if (!io) {
    throw new Error("Socket.IO has not been initialized");
  }

  return io;
}

// Disconnect every active socket belonging to a specific user.
export function disconnectUserSockets(
  userId: string,
  code: string = "SESSION_REVOKED",
  message: string = "Your session is no longer authorized.",
): void {
  if (!io || !userId.trim()) {
    return;
  }

  const room = getUserRoom(userId);

  // Notify the affected user's connected devices.
  io.to(room).emit("auth:session-ended", {
    code,
    message,
  });

  // Disconnect all sockets belonging to the affected user.
  io.in(room).disconnectSockets(true);
}