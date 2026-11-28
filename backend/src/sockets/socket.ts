import type { Server as HttpServer } from "node:http";
import { Server } from "socket.io";

import { authenticateSocket } from "../middleware/socket-auth.middleware";
import { registerProjectSocket } from "./project.socket";

let io: Server | null = null;

// Initialize the Socket.IO server.
export function initializeSocket(httpServer: HttpServer): Server {
  if (io) {
    return io;
  }

  io = new Server(httpServer);

  // Authenticate incoming socket connections.
  io.use(authenticateSocket);

  // Handle authenticated connections.
  io.on("connection", (socket) => {
    console.log(`Socket connected: ${socket.id}`);
    console.log(`Authenticated user: ${socket.data.userId}`);

    // Register project room events.
    registerProjectSocket(socket);

    // Handle disconnections.
    socket.on("disconnect", (reason) => {
      console.log(`Socket disconnected: ${socket.id} (${reason})`);
    });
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