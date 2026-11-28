import type { Socket } from "socket.io";
import { prisma } from "../lib/prisma";

// Generate a consistent room name for each project.
export function getProjectRoom(projectId: string): string {
  return `project:${projectId}`;
}

// Register project-specific socket events.
export function registerProjectSocket(socket: Socket): void {
  // Join a project room.
  socket.on("project:join", async (projectId: unknown) => {
    try {
      if (typeof projectId !== "string" || !projectId.trim()) {
        socket.emit("project:error", {
          message: "Invalid project ID",
        });
        return;
      }

      const project = await prisma.project.findUnique({
        where: { id: projectId },
        select: { id: true },
      });

      if (!project) {
        socket.emit("project:error", {
          message: "Project not found",
        });
        return;
      }

      if (!socket.connected) {
        return;
      }

      const room = getProjectRoom(projectId);

      await socket.join(room);

      socket.emit("project:joined", {
        projectId,
      });

      console.log(`Socket ${socket.id} joined ${room}`);
    } catch (error) {
      console.error("Failed to join project room:", error);

      socket.emit("project:error", {
        message: "Failed to join project room",
      });
    }
  });

  // Leave a project room.
  socket.on("project:leave", async (projectId: unknown) => {
    try {
      if (typeof projectId !== "string" || !projectId.trim()) {
        socket.emit("project:error", {
          message: "Invalid project ID",
        });
        return;
      }

      const room = getProjectRoom(projectId);

      await socket.leave(room);

      socket.emit("project:left", {
        projectId,
      });

      console.log(`Socket ${socket.id} left ${room}`);
    } catch (error) {
      console.error("Failed to leave project room:", error);

      socket.emit("project:error", {
        message: "Failed to leave project room",
      });
    }
  });
}