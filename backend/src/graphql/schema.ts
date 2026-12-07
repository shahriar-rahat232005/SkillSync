export const typeDefs = `#graphql
  enum ProjectCategory {
    RESEARCH
    PROGRAMMING
    ACADEMIC
    STARTUP
    CREATIVE
    TECHNICAL
    OTHER
  }

  enum ProjectStatus {
    OPEN
    IN_PROGRESS
    COMPLETED
    CANCELLED
  }

  enum UserRole {
    USER
    ADMIN
  }

  type UserProfile {
    id: ID!
    fullName: String!
    username: String!
    email: String!
    phone: String
    role: UserRole!
    isEmailVerified: Boolean!
    isPhoneVerified: Boolean!
    profileImageUrl: String
    createdAt: String!
    skills: [String!]!
  }

  type ProjectOwner {
    id: ID!
    fullName: String!
    username: String!
    profileImageUrl: String
  }

  type ProjectSkill {
    id: ID!
    skillName: String!
  }

  type ProjectCounts {
    joinRequests: Int!
    likes: Int!
    comments: Int!
  }

  type Project {
    id: ID!
    title: String!
    description: String!
    category: ProjectCategory!
    status: ProjectStatus!
    location: String
    teamSize: Int!
    deadline: String
    latitude: Float
    longitude: Float
    youtubeVideoId: String
    coverImageUrl: String
    ownerId: ID!
    owner: ProjectOwner!
    requiredSkills: [ProjectSkill!]!
    createdAt: String!
    updatedAt: String!
    _count: ProjectCounts!
  }

  type Pagination {
    page: Int!
    limit: Int!
    total: Int!
    totalPages: Int!
    hasNextPage: Boolean!
    hasPreviousPage: Boolean!
  }

  type ProjectPage {
    projects: [Project!]!
    pagination: Pagination!
  }

  input ProjectFilter {
    search: String
    category: ProjectCategory
    skills: [String!]
    location: String
  }

  type Query {
    me: UserProfile!

    projects(
      page: Int = 1
      limit: Int = 10
      filter: ProjectFilter
    ): ProjectPage!

    project(id: ID!): Project

    savedProjects(
      page: Int = 1
      limit: Int = 10
    ): ProjectPage!

    mySkills: [String!]!
  }
`;