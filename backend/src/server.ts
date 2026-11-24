
import express from "express";
import authRoutes from "./routes/auth.routes";
import projectRoutes from "./routes/project.routes";
import joinRequestRoutes from "./routes/join-request.routes";
import bookmarkRoutes from "./routes/bookmark.routes";

const app = express();
const PORT = Number(process.env.PORT) || 3000;

app.use(express.json());

app.get("/api/health", (_req, res) => {
  res.status(200).json({
    success: true,
    message: "SkillSync backend is running",
    timestamp: new Date().toISOString(),
  });
});

app.use("/api/auth", authRoutes);
app.use("/api/projects", projectRoutes);
app.use("/api", joinRequestRoutes);
app.use("/api", bookmarkRoutes);

app.listen(PORT, () => {
  console.log(`SkillSync backend running at http://localhost:${PORT}`);
});
