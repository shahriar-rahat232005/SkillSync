import { ApolloServer } from "@apollo/server";

import {
  ApolloServerPluginDrainHttpServer,
} from "@apollo/server/plugin/drainHttpServer";

import {
  expressMiddleware,
} from "@as-integrations/express5";

import {
  GraphQLError,
  Kind,
} from "graphql";

import type {
  SelectionSetNode,
  FragmentDefinitionNode,
} from "graphql";

import type { Express } from "express";
import type { Server } from "node:http";

import {
  authenticate,
  requireVerifiedEmail,
} from "../middleware/auth.middleware";

import {
  createRateLimiter,
} from "../middleware/rate-limit.middleware";

import {
  createGraphQLContext,
} from "./context";

import type {
  GraphQLContext,
} from "./context";

import { typeDefs } from "./schema";
import { resolvers } from "./resolvers";

// GraphQL-specific security limits.
const MAX_QUERY_LENGTH = 15000;
const MAX_QUERY_DEPTH = 8;
const MAX_QUERY_FIELDS = 200;
const MAX_ROOT_FIELDS = 10;

function queryLimitError(message: string): never {
  throw new GraphQLError(message, {
    extensions: {
      code: "QUERY_LIMIT_EXCEEDED",
    },
  });
}

// Inspect the selected operation, including expanded fragments.
function validateQueryComplexity(
  selectionSet: SelectionSetNode,
  fragments: Map<string, FragmentDefinitionNode>,
): void {
  let totalFields = 0;
  let rootFields = 0;

  function inspect(
    set: SelectionSetNode,
    depth: number,
    activeFragments: Set<string>,
  ): void {
    if (depth > MAX_QUERY_DEPTH) {
      queryLimitError(
        "GraphQL query exceeds the maximum depth.",
      );
    }

    for (const selection of set.selections) {
      if (selection.kind === Kind.FIELD) {
        totalFields++;

        if (totalFields > MAX_QUERY_FIELDS) {
          queryLimitError(
            "GraphQL query contains too many fields.",
          );
        }

        if (depth === 1) {
          rootFields++;

          if (rootFields > MAX_ROOT_FIELDS) {
            queryLimitError(
              "GraphQL query contains too many root fields.",
            );
          }
        }

        if (selection.selectionSet) {
          inspect(
            selection.selectionSet,
            depth + 1,
            activeFragments,
          );
        }

        continue;
      }

      if (selection.kind === Kind.INLINE_FRAGMENT) {
        inspect(
          selection.selectionSet,
          depth,
          activeFragments,
        );

        continue;
      }

      if (selection.kind === Kind.FRAGMENT_SPREAD) {
        const name = selection.name.value;

        if (activeFragments.has(name)) {
          queryLimitError(
            "Circular GraphQL fragments are not allowed.",
          );
        }

        const fragment = fragments.get(name);

        if (!fragment) {
          queryLimitError(
            "Invalid GraphQL fragment.",
          );
        }

        const nextFragments =
          new Set(activeFragments);

        nextFragments.add(name);

        inspect(
          fragment.selectionSet,
          depth,
          nextFragments,
        );
      }
    }
  }

  inspect(selectionSet, 1, new Set());
}

export async function initializeGraphQL(
  app: Express,
  httpServer: Server,
): Promise<void> {
  const server =
    new ApolloServer<GraphQLContext>({
      typeDefs,
      resolvers,

      introspection:
        process.env.NODE_ENV !== "production",

      csrfPrevention: true,

      includeStacktraceInErrorResponses: false,

      allowBatchedHttpRequests: false,

      validationOptions: {
        maxErrors: 10,
      },

      plugins: [
        ApolloServerPluginDrainHttpServer({
          httpServer,
        }),

        {
          async requestDidStart() {
            return {
              async didResolveOperation({
                operation,
                document,
              }) {
                const fragments = new Map<
                  string,
                  FragmentDefinitionNode
                >();

                for (
                  const definition of document.definitions
                ) {
                  if (
                    definition.kind ===
                    Kind.FRAGMENT_DEFINITION
                  ) {
                    fragments.set(
                      definition.name.value,
                      definition,
                    );
                  }
                }

                if (!operation) {
  throw new GraphQLError(
    "Unable to resolve the GraphQL operation.",
    {
      extensions: {
        code: "OPERATION_RESOLUTION_FAILURE",
      },
    },
  );
}

validateQueryComplexity(
  operation.selectionSet,
  fragments,
);
              },
            };
          },
        },
      ],

      formatError(formattedError) {
        if (
          formattedError.extensions?.code ===
          "INTERNAL_SERVER_ERROR"
        ) {
          return {
            message:
              "Unable to complete the GraphQL request.",
            extensions: {
              code: "INTERNAL_SERVER_ERROR",
            },
          };
        }

        return formattedError;
      },
    });

  await server.start();

  app.post(
    "/api/graphql",

    (_req, res, next) => {
      res.setHeader(
        "Cache-Control",
        "no-store",
      );

      next();
    },

    // Protect authentication and database resources.
    createRateLimiter({
      windowMs: 60 * 1000,
      maxRequests: 120,
      keyType: "ip",
      message:
        "Too many GraphQL requests. Please try again later.",
    }),

    authenticate,

    requireVerifiedEmail,

    // Limit requests from individual accounts.
    createRateLimiter({
      windowMs: 60 * 1000,
      maxRequests: 60,
      keyType: "user",
      message:
        "GraphQL request limit reached. Please try again later.",
    }),

    // Reject oversized GraphQL documents.
    (req, res, next) => {
      const query = req.body?.query;

      if (
        typeof query === "string" &&
        query.length > MAX_QUERY_LENGTH
      ) {
        res.status(400).json({
          errors: [
            {
              message:
                "GraphQL query is too large.",
              extensions: {
                code: "QUERY_LIMIT_EXCEEDED",
              },
            },
          ],
        });

        return;
      }

      next();
    },

    expressMiddleware(server, {
      context: async ({ req }) =>
        createGraphQLContext(req),
    }),
  );

  console.log(
    "GraphQL API initialized at /api/graphql",
  );
}