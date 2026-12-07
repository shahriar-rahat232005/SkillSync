import { NavLink } from "react-router-dom";

import {
  Layers3,
  ShieldCheck,
  LogOut,
  X,
} from "lucide-react";

import { navigationItems } from "../../config/navigation";
import { useAuth } from "../../hooks/useAuth";
import UserAvatar from "../ui/UserAvatar";

interface SidebarProps {
  mobile?: boolean;
  onNavigate?: () => void;
  onClose?: () => void;
}

export default function Sidebar({
  mobile = false,
  onNavigate,
  onClose,
}: SidebarProps) {
  const { user, logout } = useAuth();

  return (
    <aside className="flex h-full w-64 shrink-0 flex-col bg-heading text-white">
      <div className="flex h-20 shrink-0 items-center gap-3 border-b border-white/10 px-5">
        <div className="rounded-xl bg-primary p-2.5">
          <Layers3 size={25} />
        </div>

        <div className="min-w-0 flex-1">
          <h1 className="text-xl font-bold tracking-tight">
            SkillSync
          </h1>

          <p className="text-[11px] text-slate-400">
            Administration Portal
          </p>
        </div>

        {mobile && (
          <button
            type="button"
            aria-label="Close navigation"
            onClick={onClose}
            className="rounded-lg p-1.5 text-slate-400 hover:bg-white/10 hover:text-white"
          >
            <X size={20} />
          </button>
        )}
      </div>

      <div className="flex-1 overflow-y-auto px-3 py-6">
        <p className="mb-3 px-3 text-[10px] font-semibold uppercase tracking-widest text-slate-500">
          Workspace
        </p>

        <nav aria-label="Main navigation" className="space-y-1.5">
          {navigationItems.map((item) => {
            const Icon = item.icon;

            return (
              <NavLink
                key={item.path}
                to={item.path}
                end={item.path === "/dashboard"}
                onClick={onNavigate}
                className={({ isActive }) =>
                  `flex items-center gap-3 rounded-xl px-3.5 py-3 text-sm font-medium transition-colors ${
                    isActive
                      ? "bg-primary text-white shadow-sm"
                      : "text-slate-400 hover:bg-white/10 hover:text-white"
                  }`
                }
              >
                <Icon size={20} />
                <span>{item.label}</span>
              </NavLink>
            );
          })}
        </nav>

        <div className="mx-3 mt-8 rounded-xl border border-white/10 bg-white/5 p-3">
          <div className="flex items-center gap-2 text-xs font-semibold text-slate-300">
            <ShieldCheck
              size={17}
              className="text-emerald-400"
            />
            Administrator access
          </div>

          <p className="mt-2 text-[11px] leading-relaxed text-slate-500">
            This workspace is restricted to authorized
            SkillSync administrators.
          </p>
        </div>
      </div>

      <div className="shrink-0 border-t border-white/10 p-4">
        <div className="mb-4 flex items-center gap-3">
          <UserAvatar
            name={user?.fullName ?? "Administrator"}
            imageUrl={user?.profileImageUrl}
            className="h-10 w-10 bg-white/10 text-white"
          />

          <div className="min-w-0 flex-1">
            <p className="truncate text-sm font-semibold">
              {user?.fullName}
            </p>

            <p className="truncate text-xs text-slate-400">
              @{user?.username}
            </p>
          </div>
        </div>

        <button
          type="button"
          onClick={logout}
          className="flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-medium text-slate-400 transition hover:bg-red-500/10 hover:text-red-300"
        >
          <LogOut size={19} />
          Sign out
        </button>
      </div>
    </aside>
  );
}