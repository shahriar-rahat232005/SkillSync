import type { Pagination, SortOrder } from "./users";

export type ProjectStatus =
  | "OPEN"
  | "IN_PROGRESS"
  | "COMPLETED"
  | "CANCELLED";

export interface AdminProject {
  id: string;
  title: string;
  description: string;
  category: string;
  status: ProjectStatus;
  location: string | null;
  teamSize: number;
  deadline: string | null;
  coverImageUrl: string | null;
  createdAt: string;
  updatedAt: string;
  owner: {
    id: string;
    fullName: string;
    username: string;
    profileImageUrl: string | null;
  };
  requiredSkills: {
    id: string;
    skillName: string;
  }[];
  _count: {
    joinRequests: number;
    likes: number;
    comments: number;
    ratings: number;
    attachments: number;
  };
}

export interface ProjectVisibility {
  id: string;
  title: string;
  status: ProjectStatus;
  isHidden: boolean;
  moderationReason: string | null;
  hiddenAt: string | null;
  updatedAt: string;
}

export interface ProjectListQuery {
  page: number;
  limit: number;
  search?: string;
  category?: string;
  status?: ProjectStatus;
  sort: SortOrder;
}

export interface ProjectListResult {
  projects: AdminProject[];
  pagination: Pagination;
}

export interface ProjectDetailsResult {
  project: AdminProject;
  visibility: ProjectVisibility;
}