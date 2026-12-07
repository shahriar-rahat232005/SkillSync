export interface DashboardStatistics {
  totalUsers: number;
  verifiedUsers: number;
  unverifiedUsers: number;
  totalAdmins: number;
  newUsersLast30Days: number;

  totalProjects: number;
  openProjects: number;
  inProgressProjects: number;
  completedProjects: number;
  cancelledProjects: number;
  activeProjects: number;
  newProjectsLast30Days: number;

  totalJoinRequests: number;
  pendingJoinRequests: number;
  acceptedJoinRequests: number;

  totalLikes: number;
  totalComments: number;
  totalRatings: number;
  totalMessages: number;
  averageRating: number | null;
}

export interface CategoryCount {
  category: string;
  count: number;
}

export interface StatusCount {
  status: string;
  count: number;
}

export interface RatingCount {
  score: number;
  count: number;
}

export interface RecentUser {
  id: string;
  fullName: string;
  username: string;
  email: string;
  role: "USER" | "ADMIN";
  isEmailVerified: boolean;
  isPhoneVerified: boolean;
  profileImageUrl: string | null;
  createdAt: string;
  updatedAt: string;

  _count: {
    ownedProjects: number;
    joinRequests: number;
    comments: number;
    ratingsReceived: number;
  };
}

export interface RecentProject {
  id: string;
  title: string;
  description: string;
  category: string;
  status: string;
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

export interface DashboardData {
  statistics: DashboardStatistics;
  projectCategories: CategoryCount[];
  recentUsers: RecentUser[];
  recentProjects: RecentProject[];
  generatedAt: string;
}

export interface DailyActivity {
  date: string;
  users: number;
  projects: number;
  likes: number;
  comments: number;
  messages: number;
}

export interface AnalyticsData {
  days: number;
  timezone: string;
  dailyActivity: DailyActivity[];
  projectStatuses: StatusCount[];
  projectCategories: CategoryCount[];
  ratingDistribution: RatingCount[];
  joinRequestStatuses: StatusCount[];
  generatedAt: string;
}

export interface ReportSummary {
  totalReports: number;
  pendingReports: number;
  underReviewReports: number;
  resolvedReports: number;
  dismissedReports: number;
  activeReports: number;
  totalBlocks: number;
}

export interface DashboardOverview {
  dashboard: DashboardData;
  analytics: AnalyticsData;
  reports: ReportSummary;
}

export interface ApiResponse<T> {
  success: boolean;
  message?: string;
  data: T;
}

export type AnalyticsPeriod = 7 | 14 | 30 | 60 | 90;