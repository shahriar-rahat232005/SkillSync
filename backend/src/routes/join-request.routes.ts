import { Router } from "express";
import { ProjectStatus } from "../generated/prisma/enums";
import { prisma } from "../lib/prisma";

import {
  authenticate,
  requireVerifiedEmail,
  type AuthenticatedRequest,
} from "../middleware/auth.middleware";

import {
  requireVisibleProject,
} from "../middleware/project-moderation.middleware";

import {
  createJoinRequestSchema,
  updateJoinRequestSchema,
} from "../validators/project.validator";

import {
  createActivityNotification,
  publishActivityNotification,
} from "../services/notification.service";

const router = Router();

// 1. Submit a join request for a visible project.
router.post(
  "/projects/:id/join-requests",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        createJoinRequestSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid join request information",
          errors: validation.error.flatten().fieldErrors,
        });
        return;
      }

      const projectId = req.params.id as string;
      const userId = req.userId!;

      const result = await prisma.$transaction(
        async (tx) => {
          // Serialize project moderation and join requests.
          const lockedProjects =
            await tx.$queryRaw<Array<{ id: string }>>`
              SELECT id
              FROM Project
              WHERE id = ${projectId}
              FOR UPDATE
            `;

          if (lockedProjects.length === 0) {
            return {
              error: "PROJECT_NOT_FOUND",
            } as const;
          }

          const project = await tx.project.findUnique({
            where: {
              id: projectId,
              isHidden: false,
            },
            select: {
              id: true,
              ownerId: true,
              status: true,
              deadline: true,
            },
          });

          if (!project) {
            return {
              error: "PROJECT_NOT_FOUND",
            } as const;
          }

          if (project.ownerId === userId) {
            return {
              error: "OWN_PROJECT",
            } as const;
          }

          if (project.status !== ProjectStatus.OPEN) {
            return {
              error: "PROJECT_CLOSED",
            } as const;
          }

          if (
            project.deadline &&
            project.deadline.getTime() <= Date.now()
          ) {
            return {
              error: "DEADLINE_PASSED",
            } as const;
          }

          const joinRequest = await tx.joinRequest.create({
            data: {
              message: validation.data.message || null,
              projectId: project.id,
              userId,
            },
            include: {
              user: {
                select: {
                  id: true,
                  fullName: true,
                  username: true,
                },
              },
              project: {
                select: {
                  id: true,
                  title: true,
                },
              },
            },
          });

          const notification =
            await createActivityNotification(tx, {
              type: "JOIN_REQUEST",
              title: "New join request",
              content:
                `${joinRequest.user.fullName} requested to join ${joinRequest.project.title}.`,
              recipientId: project.ownerId,
              actorId: userId,
              projectId,
            });

          return {
            joinRequest,
            notification,
          };
        },
      );

      if ("error" in result) {
        switch (result.error) {
          case "PROJECT_NOT_FOUND":
            res.status(404).json({
              success: false,
              code: "PROJECT_NOT_FOUND",
              message: "Project not found",
            });
            return;

          case "OWN_PROJECT":
            res.status(400).json({
              success: false,
              message:
                "You cannot request to join your own project",
            });
            return;

          case "PROJECT_CLOSED":
            res.status(400).json({
              success: false,
              message:
                "This project is not accepting join requests",
            });
            return;

          case "DEADLINE_PASSED":
            res.status(400).json({
              success: false,
              message: "The project deadline has passed",
            });
            return;
        }
      }

      publishActivityNotification(
        result.notification ?? null,
      );

      res.status(201).json({
        success: true,
        message: "Join request submitted successfully",
        data: {
          joinRequest: result.joinRequest,
        },
      });
    } catch (error) {
      console.error("Submit join request error:", error);

      if (
        typeof error === "object" &&
        error !== null &&
        "code" in error &&
        error.code === "P2002"
      ) {
        res.status(409).json({
          success: false,
          message:
            "You have already submitted a request for this project",
        });
        return;
      }

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while submitting the request",
      });
    }
  },
);

// 2. Get all join requests for a visible project.
// Only the project owner can access this endpoint.
router.get(
  "/projects/:id/join-requests",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const projectId = req.params.id as string;

      const result = await prisma.$transaction(
        async (tx) => {
          const project = await tx.project.findUnique({
            where: {
              id: projectId,
              isHidden: false,
            },
            select: {
              id: true,
              title: true,
              ownerId: true,
            },
          });

          if (!project) {
            return {
              error: "PROJECT_NOT_FOUND",
            } as const;
          }

          if (project.ownerId !== req.userId) {
            return {
              error: "FORBIDDEN",
            } as const;
          }

          const joinRequests =
            await tx.joinRequest.findMany({
              where: {
                projectId,
              },
              include: {
                user: {
                  select: {
                    id: true,
                    fullName: true,
                    username: true,
                    email: true,
                  },
                },
              },
              orderBy: {
                createdAt: "desc",
              },
            });

          return {
            project: {
              id: project.id,
              title: project.title,
            },
            joinRequests,
          };
        },
      );

      if ("error" in result) {
        switch (result.error) {
          case "PROJECT_NOT_FOUND":
            res.status(404).json({
              success: false,
              code: "PROJECT_NOT_FOUND",
              message: "Project not found",
            });
            return;

          case "FORBIDDEN":
            res.status(403).json({
              success: false,
              message:
                "Only the project owner can view join requests",
            });
            return;
        }
      }

      res.status(200).json({
        success: true,
        message: "Join requests retrieved successfully",
        data: {
          project: result.project,
          joinRequests: result.joinRequests,
        },
      });
    } catch (error) {
      console.error("Get join requests error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while retrieving join requests",
      });
    }
  },
);

// 3. Accept or reject a join request.
// Only the owner of a visible project can manage requests.
router.patch(
  "/projects/:id/join-requests/:requestId",
  authenticate,
  requireVerifiedEmail,
  requireVisibleProject,
  async (req: AuthenticatedRequest, res) => {
    try {
      const validation =
        updateJoinRequestSchema.safeParse(req.body);

      if (!validation.success) {
        res.status(400).json({
          success: false,
          message: "Invalid join request decision",
          errors: validation.error.flatten().fieldErrors,
        });
        return;
      }

      const projectId = req.params.id as string;
      const requestId = req.params.requestId as string;
      const { status } = validation.data;

      const result = await prisma.$transaction(
        async (tx) => {
          // Lock the project row to serialize concurrent
          // acceptances and administrative visibility changes.
          const lockedProjects =
            await tx.$queryRaw<Array<{ id: string }>>`
              SELECT id
              FROM Project
              WHERE id = ${projectId}
              FOR UPDATE
            `;

          if (lockedProjects.length === 0) {
            return {
              error: "PROJECT_NOT_FOUND",
            } as const;
          }

          const project = await tx.project.findUnique({
            where: {
              id: projectId,
              isHidden: false,
            },
          });

          if (!project) {
            return {
              error: "PROJECT_NOT_FOUND",
            } as const;
          }

          if (project.ownerId !== req.userId) {
            return {
              error: "FORBIDDEN",
            } as const;
          }

          const joinRequest =
            await tx.joinRequest.findFirst({
              where: {
                id: requestId,
                projectId,
              },
            });

          if (!joinRequest) {
            return {
              error: "REQUEST_NOT_FOUND",
            } as const;
          }

          if (joinRequest.status !== "PENDING") {
            return {
              error: "ALREADY_PROCESSED",
            } as const;
          }

          if (status === "ACCEPTED") {
            if (project.status !== ProjectStatus.OPEN) {
              return {
                error: "PROJECT_CLOSED",
              } as const;
            }

            if (
              project.deadline &&
              project.deadline.getTime() <= Date.now()
            ) {
              return {
                error: "DEADLINE_PASSED",
              } as const;
            }

            const acceptedCount =
              await tx.joinRequest.count({
                where: {
                  projectId,
                  status: "ACCEPTED",
                },
              });

            // The project owner occupies one team position.
            if (acceptedCount + 1 >= project.teamSize) {
              return {
                error: "TEAM_FULL",
              } as const;
            }
          }

          const updatedRequest =
            await tx.joinRequest.update({
              where: {
                id: requestId,
              },
              data: {
                status,
              },
              include: {
                user: {
                  select: {
                    id: true,
                    fullName: true,
                    username: true,
                  },
                },
                project: {
                  select: {
                    id: true,
                    title: true,
                    teamSize: true,
                  },
                },
              },
            });

          const notification =
            await createActivityNotification(tx, {
              type:
                status === "ACCEPTED"
                  ? "JOIN_REQUEST_ACCEPTED"
                  : "JOIN_REQUEST_REJECTED",

              title:
                status === "ACCEPTED"
                  ? "Join request accepted"
                  : "Join request rejected",

              content:
                `Your request to join ${project.title} was ${status.toLowerCase()}.`,

              recipientId: updatedRequest.userId,
              actorId: req.userId!,
              projectId,
            });

          return {
            joinRequest: updatedRequest,
            notification,
          };
        },
      );

      if ("error" in result) {
        switch (result.error) {
          case "PROJECT_NOT_FOUND":
            res.status(404).json({
              success: false,
              code: "PROJECT_NOT_FOUND",
              message: "Project not found",
            });
            return;

          case "FORBIDDEN":
            res.status(403).json({
              success: false,
              message:
                "Only the project owner can manage join requests",
            });
            return;

          case "REQUEST_NOT_FOUND":
            res.status(404).json({
              success: false,
              message: "Join request not found",
            });
            return;

          case "ALREADY_PROCESSED":
            res.status(400).json({
              success: false,
              message:
                "This join request has already been processed",
            });
            return;

          case "PROJECT_CLOSED":
            res.status(400).json({
              success: false,
              message:
                "This project is not accepting new members",
            });
            return;

          case "DEADLINE_PASSED":
            res.status(400).json({
              success: false,
              message: "The project deadline has passed",
            });
            return;

          case "TEAM_FULL":
            res.status(400).json({
              success: false,
              message:
                "The project team has reached its maximum size",
            });
            return;
        }
      }

      publishActivityNotification(
        result.notification ?? null,
      );

      res.status(200).json({
        success: true,
        message:
          status === "ACCEPTED"
            ? "Join request accepted successfully"
            : "Join request rejected successfully",
        data: {
          joinRequest: result.joinRequest,
        },
      });
    } catch (error) {
      console.error("Update join request error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while updating the join request",
      });
    }
  },
);

// 4. Get all join requests submitted by the logged-in user.
// Requests associated with hidden projects are excluded,
// but their database records remain intact.
router.get(
  "/join-requests/me",
  authenticate,
  requireVerifiedEmail,
  async (req: AuthenticatedRequest, res) => {
    try {
      const joinRequests =
        await prisma.joinRequest.findMany({
          where: {
            userId: req.userId!,
            project: {
              isHidden: false,
            },
          },
          include: {
            project: {
              select: {
                id: true,
                title: true,
                description: true,
                category: true,
                status: true,
                location: true,
                teamSize: true,
                deadline: true,
                owner: {
                  select: {
                    id: true,
                    fullName: true,
                    username: true,
                  },
                },
              },
            },
          },
          orderBy: {
            createdAt: "desc",
          },
        });

      res.status(200).json({
        success: true,
        message:
          "Your join requests retrieved successfully",
        data: {
          joinRequests,
        },
      });
    } catch (error) {
      console.error("Get my join requests error:", error);

      res.status(500).json({
        success: false,
        message:
          "An unexpected error occurred while retrieving your join requests",
      });
    }
  },
);

export default router;