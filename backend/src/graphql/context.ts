import { GraphQLError } from "graphql";

import type {
  AuthenticatedRequest,
} from "../middleware/auth.middleware";

export interface GraphQLContext {
  userId: string;
}

export function createGraphQLContext(
  req: AuthenticatedRequest,
): GraphQLContext {
  if (!req.userId) {
    throw new GraphQLError(
      "Authentication is required",
      {
        extensions: {
          code: "UNAUTHENTICATED",
          http: {
            status: 401,
          },
        },
      },
    );
  }

  if (req.isEmailVerified !== true) {
    throw new GraphQLError(
      "Please verify your email address to continue",
      {
        extensions: {
          code: "EMAIL_VERIFICATION_REQUIRED",
          http: {
            status: 403,
          },
        },
      },
    );
  }

  return {
    userId: req.userId,
  };
}