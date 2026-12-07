import type { Socket } from "socket.io";

import { prisma } from "../lib/prisma";

// Maximum project room subscriptions per socket.
const MAX_PROJECT_ROOMS = 100;

// Maximum queued room operations per socket.
const MAX_PENDING_OPERATIONS = 200;

// Generate a consistent room name for each project.
export function getProjectRoom(projectId: string): string {
  return `project:${projectId}`;
}

// Validate incoming project IDs.
function isValidProjectId(
  projectId: unknown,
): projectId is string {
  return (
    typeof projectId === "string" &&
    projectId.length > 0 &&
    projectId.length <= 191 &&
    projectId === projectId.trim()
  );
}

// End an unauthorized socket session.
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

// Check whether the socket's JWT is still valid.
function hasValidSession(socket: Socket): boolean {
  if (!socket.connected) {
    return false;
  }

  const userId = socket.data.userId;
  const tokenExpiresAt = socket.data.tokenExpiresAt;

  if (
    typeof userId !== "string" ||
    !userId.trim() ||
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

  return true;
}

// Verify the user's current authorization status.
async function isAuthorizedSocket(
  socket: Socket,
): Promise<boolean> {
  if (!hasValidSession(socket)) {
    return false;
  }

  const userId = socket.data.userId as string;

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

  // Recheck the connection after the asynchronous query.
  if (!hasValidSession(socket)) {
    return false;
  }

  if (!user) {
    endSocketSession(
      socket,
      "USER_NOT_FOUND",
      "User account no longer exists.",
    );

    return false;
  }

  // Suspended users cannot subscribe to project events.
  if (user.isSuspended) {
    endSocketSession(
      socket,
      "ACCOUNT_SUSPENDED",
      "Your account has been suspended.",
    );

    return false;
  }

  if (user.isEmailVerified !== true) {
    endSocketSession(
      socket,
      "EMAIL_VERIFICATION_REQUIRED",
      "Please verify your email address to continue.",
    );

    return false;
  }

  // Reject connections established before an email change.
  if (socket.data.userEmail !== user.email) {
    endSocketSession(
      socket,
      "SESSION_REVOKED",
      "Your account information has changed. Please reconnect.",
    );

    return false;
  }

  socket.data.isEmailVerified = true;

  return true;
}

// Check whether a project exists and is publicly visible.
async function isVisibleProject(
  projectId: string,
): Promise<boolean> {
  const project = await prisma.project.findUnique({
    where: {
      id: projectId,
      isHidden: false,
    },
    select: {
      id: true,
    },
  });

  return project !== null;
}

// Count current project room subscriptions.
function countProjectRooms(socket: Socket): number {
  let count = 0;

  for (const room of socket.rooms) {
    if (room.startsWith("project:")) {
      count++;
    }
  }

  return count;
}

// Register project-specific socket events.
export function registerProjectSocket(
  socket: Socket,
): void {
  // Process room operations sequentially.
  let operationQueue: Promise<void> = Promise.resolve();

  let pendingOperations = 0;

  function enqueueOperation(
    operation: () => Promise<void>,
  ): void {
    if (!socket.connected) {
      return;
    }

    if (pendingOperations >= MAX_PENDING_OPERATIONS) {
      socket.emit("project:error", {
        code: "TOO_MANY_OPERATIONS",
        message: "Too many pending project room operations.",
      });

      return;
    }

    pendingOperations++;

    operationQueue = operationQueue
      .then(async () => {
        if (!socket.connected) {
          return;
        }

        await operation();
      })
      .catch((error: unknown) => {
        console.error(
          "Project room operation failed:",
          error,
        );

        if (socket.connected) {
          socket.emit("project:error", {
            code: "PROJECT_ROOM_ERROR",
            message: "Unable to process project room operation.",
          });
        }
      })
      .finally(() => {
        pendingOperations--;
      });
  }

  // Join a visible project room.
  socket.on("project:join", (projectId: unknown) => {
    if (!isValidProjectId(projectId)) {
      socket.emit("project:error", {
        code: "INVALID_PROJECT_ID",
        message: "Invalid project ID",
      });

      return;
    }

    enqueueOperation(async () => {
      const authorized = await isAuthorizedSocket(socket);

      if (!authorized) {
        return;
      }

      const room = getProjectRoom(projectId);

      // Check visibility before acknowledging an existing
      // subscription or creating a new one.
      const visible = await isVisibleProject(projectId);

      if (!hasValidSession(socket)) {
        return;
      }

      if (!visible) {
        await socket.leave(room);

        if (socket.connected) {
          socket.emit("project:error", {
            code: "PROJECT_NOT_FOUND",
            message: "Project not found",
          });
        }

        return;
      }

      // Prevent excessive project room subscriptions.
      // Existing subscriptions do not consume another position.
      if (
        !socket.rooms.has(room) &&
        countProjectRooms(socket) >= MAX_PROJECT_ROOMS
      ) {
        socket.emit("project:error", {
          code: "PROJECT_ROOM_LIMIT_REACHED",
          message: "Maximum project room subscriptions reached.",
        });

        return;
      }

      // Recheck authorization before joining the room.
      const stillAuthorized =
        await isAuthorizedSocket(socket);

      if (!stillAuthorized) {
        return;
      }

      try {
        // Joining an existing room is idempotent.
        await socket.join(room);

        if (!hasValidSession(socket)) {
          await socket.leave(room);
          return;
        }

        // Recheck visibility after joining to reduce the race
        // between administrative hiding and room subscription.
        const stillVisible =
          await isVisibleProject(projectId);

        if (!hasValidSession(socket)) {
          await socket.leave(room);
          return;
        }

        if (!stillVisible) {
          await socket.leave(room);

          if (socket.connected) {
            socket.emit("project:error", {
              code: "PROJECT_NOT_FOUND",
              message: "Project not found",
            });
          }

          return;
        }

        // Recheck account authorization after the room join.
        const finalAuthorization =
          await isAuthorizedSocket(socket);

        if (!finalAuthorization) {
          await socket.leave(room);
          return;
        }

        // The moderation endpoint may have removed the socket
        // from the room during the asynchronous checks.
        if (!socket.rooms.has(room)) {
          if (socket.connected) {
            socket.emit("project:error", {
              code: "PROJECT_NOT_FOUND",
              message: "Project not found",
            });
          }

          return;
        }

        socket.emit("project:joined", {
          projectId,
        });

        console.log(
          `Socket ${socket.id} joined ${room}`,
        );
      } catch (error) {
        // Fail closed if a post-join database check fails.
        await socket.leave(room);
        throw error;
      }
    });
  });

  // Leave a project room.
  socket.on("project:leave", (projectId: unknown) => {
    if (!isValidProjectId(projectId)) {
      socket.emit("project:error", {
        code: "INVALID_PROJECT_ID",
        message: "Invalid project ID",
      });

      return;
    }

    enqueueOperation(async () => {
      if (!hasValidSession(socket)) {
        return;
      }

      const room = getProjectRoom(projectId);

      await socket.leave(room);

      if (!socket.connected) {
        return;
      }

      socket.emit("project:left", {
        projectId,
      });

      console.log(
        `Socket ${socket.id} left ${room}`,
      );
    });
  });
}