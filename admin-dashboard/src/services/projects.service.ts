import { api, ApiError } from "./api.service";

import type { ApiResponse } from "../types/analytics";

import type {
  AdminProject,
  ProjectVisibility,
  ProjectListQuery,
  ProjectListResult,
  ProjectDetailsResult,
} from "../types/projects";

function unwrap<T>(response: ApiResponse<T>): T {
  if (!response.success || response.data == null) {
    throw new ApiError(
      response.message || "Unable to retrieve project information.",
    );
  }

  return response.data;
}

export const projectsService = {
  async getProjects(
    query: ProjectListQuery,
    signal?: AbortSignal,
  ): Promise<ProjectListResult> {
    const response = await api.get<
      ApiResponse<ProjectListResult>
    >("/admin/projects", {
      params: query,
      signal,
    });

    return unwrap(response.data);
  },

  async getProject(
    projectId: string,
    signal?: AbortSignal,
  ): Promise<AdminProject> {
    const response = await api.get<
      ApiResponse<{ project: AdminProject }>
    >(
      `/admin/projects/${encodeURIComponent(projectId)}`,
      { signal },
    );

    return unwrap(response.data).project;
  },

  async getVisibility(
    projectId: string,
    signal?: AbortSignal,
  ): Promise<ProjectVisibility> {
    const response = await api.get<
      ApiResponse<{ project: ProjectVisibility }>
    >(
      `/admin/projects/${encodeURIComponent(projectId)}/visibility`,
      { signal },
    );

    return unwrap(response.data).project;
  },

  async getProjectDetails(
    projectId: string,
    signal?: AbortSignal,
  ): Promise<ProjectDetailsResult> {
    const [project, visibility] = await Promise.all([
      this.getProject(projectId, signal),
      this.getVisibility(projectId, signal),
    ]);

    return {
      project,
      visibility,
    };
  },

  async updateVisibility(
    projectId: string,
    active: boolean,
    reason: string,
  ): Promise<ProjectVisibility> {
    const response = await api.patch<
      ApiResponse<{ project: ProjectVisibility }>
    >(
      `/admin/projects/${encodeURIComponent(projectId)}/visibility`,
      {
        active,
        reason: reason.trim(),
      },
    );

    return unwrap(response.data).project;
  },
};