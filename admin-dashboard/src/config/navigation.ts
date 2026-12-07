import {
  LayoutDashboard,
  UsersRound,
  FolderKanban,
  Flag,
  ChartNoAxesCombined,
  Settings,
} from "lucide-react";

import type { LucideIcon } from "lucide-react";

export interface NavigationItem {
  label: string;
  path: string;
  icon: LucideIcon;
  description: string;
}

export const navigationItems: NavigationItem[] = [
  {
    label: "Overview",
    path: "/dashboard",
    icon: LayoutDashboard,
    description: "Monitor your platform at a glance.",
  },
  {
    label: "Users",
    path: "/users",
    icon: UsersRound,
    description: "Manage SkillSync user accounts.",
  },
  {
    label: "Projects",
    path: "/projects",
    icon: FolderKanban,
    description: "Manage collaboration projects.",
  },
  {
    label: "Reports",
    path: "/reports",
    icon: Flag,
    description: "Review reports and moderation activity.",
  },
  {
    label: "Analytics",
    path: "/analytics",
    icon: ChartNoAxesCombined,
    description: "Explore platform activity and growth.",
  },
  {
    label: "Settings",
    path: "/settings",
    icon: Settings,
    description: "Manage your administrator workspace.",
  },
];