import { prisma } from "../lib/prisma";
import { ProjectStatus } from "../generated/prisma/enums";

export type RatingEligibilityResult =
  | {
      eligible: true;
    }
  | {
      eligible: false;
      statusCode: number;
      message: string;
    };

export async function checkRatingEligibility(
  projectId: string,
  reviewerId: string,
  recipientId: string,
): Promise<RatingEligibilityResult> {
  // Prevent self-rating.
  if (reviewerId === recipientId) {
    return {
      eligible: false,
      statusCode: 400,
      message: "You cannot rate yourself",
    };
  }

  // Retrieve the project and accepted collaborators.
  const project = await prisma.project.findUnique({
    where: {
      id: projectId,
    },
    select: {
      id: true,
      ownerId: true,
      status: true,
      joinRequests: {
        where: {
          status: "ACCEPTED",
        },
        select: {
          userId: true,
        },
      },
    },
  });

  if (!project) {
    return {
      eligible: false,
      statusCode: 404,
      message: "Project not found",
    };
  }

  // Ratings are available only for completed projects.
  if (project.status !== ProjectStatus.COMPLETED) {
    return {
      eligible: false,
      statusCode: 400,
      message: "Ratings are only allowed for completed projects",
    };
  }

  // Include the project owner and accepted members.
  const collaboratorIds = new Set<string>([
    project.ownerId,
    ...project.joinRequests.map(
      (request) => request.userId,
    ),
  ]);

  // Verify reviewer membership.
  if (!collaboratorIds.has(reviewerId)) {
    return {
      eligible: false,
      statusCode: 403,
      message: "You are not a collaborator on this project",
    };
  }

  // Verify recipient membership.
  if (!collaboratorIds.has(recipientId)) {
    return {
      eligible: false,
      statusCode: 403,
      message: "You can only rate collaborators on this project",
    };
  }

  return {
    eligible: true,
  };
}