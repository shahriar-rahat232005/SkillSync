import "dotenv/config";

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
import adminRoutes from "./routes/admin.routes";
import moderationRoutes from "./routes/moderation.routes";
import reportRoutes from "./routes/report.routes";
import blockRoutes from "./routes/block.routes";
import adminReportRoutes from "./routes/admin-report.routes";

import {
  preventSuspendedLogin,
} from "./middleware/login-moderation.middleware";

import {
  createRateLimiter,
} from "./middleware/rate-limit.middleware";

import {
  initializeSocket,
} from "./sockets/socket";

import {
  initializeGraphQL,
} from "./graphql/server";

const app = express();

const PORT =
  Number(process.env.PORT) || 3000;

app.use(
  cors({
    origin:
      /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/,

    methods: [
      "GET",
      "POST",
      "PUT",
      "PATCH",
      "DELETE",
      "OPTIONS",
    ],

    allowedHeaders: [
      "Content-Type",
      "Authorization",
      "Apollo-Require-Preflight",
      "X-Apollo-Operation-Name",
    ],

    credentials: true,
  }),
);

const httpServer = createServer(app);

initializeSocket(httpServer);

app.use(express.json());

app.get("/api/health", (_req, res) => {
  res.status(200).json({
    success: true,
    message: "SkillSync backend is running",
    timestamp: new Date().toISOString(),
  });
});

// Reject suspended accounts before login.
app.post(
  "/api/auth/login",

  createRateLimiter({
    windowMs: 60 * 1000,
    maxRequests: 30,
    keyType: "ip",
  }),

  preventSuspendedLogin,
);

// Authentication.
app.use("/api/auth", authRoutes);

// Administration.
app.use("/api/admin", adminRoutes);
app.use("/api/admin", moderationRoutes);
app.use("/api/admin", adminReportRoutes);

// Reporting and user blocking.
app.use("/api", reportRoutes);
app.use("/api", blockRoutes);

// Existing REST APIs.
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

async function startServer(): Promise<void> {
  await initializeGraphQL(
    app,
    httpServer,
  );

  httpServer.listen(PORT, () => {
    console.log(
      `SkillSync backend running at http://localhost:${PORT}`,
    );

    console.log(
      `GraphQL API: http://localhost:${PORT}/api/graphql`,
    );

    console.log(
      `Admin API: http://localhost:${PORT}/api/admin`,
    );

    console.log(
      "Socket.IO server initialized",
    );
  });
}

startServer().catch((error) => {
  console.error(
    "Unable to start SkillSync backend:",
    error,
  );

  process.exit(1);
});