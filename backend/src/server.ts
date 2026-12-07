
import express from "express";
import cors from "cors";
import { createServer } from "node:http";

import authRoutes from "./routes/auth.routes";
import projectRoutes from "./routes/project.routes";
import joinRequestRoutes from "./routes/join-request.routes";
import bookmarkRoutes from "./routes/bookmark.routes";
import likeRoutes from "./routes/like.routes";
import commentRoutes from "./routes/comment.routes";
import ratingRoutes from "./routes/rating.routes";
import chatRoutes from "./routes/chat.routes";
import notificationRoutes from "./routes/notification.routes";
import mediaRoutes from "./routes/media.routes";
import aiRoutes from "./routes/ai.routes";

import { initializeSocket } from "./sockets/socket";

const app = express();
const PORT = Number(process.env.PORT) || 3000;

// Configure CORS for local web development.
app.use(
  cors({
    origin: /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/,
    methods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allowedHeaders: ["Content-Type", "Authorization"],
    credentials: true,
  })
);

// Create a shared HTTP server.
const httpServer = createServer(app);

// Initialize the central Socket.IO manager.
initializeSocket(httpServer);

app.use(express.json());

app.get("/api/health", (_req, res) => {
  res.status(200).json({
    success: true,
    message: "SkillSync backend is running",
    timestamp: new Date().toISOString(),
  });
});

// REST API routes.
app.use("/api/auth", authRoutes);
app.use("/api", mediaRoutes);
app.use("/api/projects", projectRoutes);
app.use("/api", joinRequestRoutes);
app.use("/api", bookmarkRoutes);
app.use("/api", likeRoutes);
app.use("/api", commentRoutes);
app.use("/api", ratingRoutes);
app.use("/api", chatRoutes);
app.use("/api", notificationRoutes);
app.use("/api/ai", aiRoutes);

// Start the shared HTTP server.
httpServer.listen(PORT, () => {
  console.log(`SkillSync backend running at http://localhost:${PORT}`);
  console.log("Socket.IO server initialized");
});
