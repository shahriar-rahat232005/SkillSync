import {
  useEffect,
  useRef,
  useState,
} from "react";

import {
  Link,
  useLocation,
} from "react-router-dom";

import {
  Menu,
  ChevronDown,
  ChevronRight,
  Settings,
  LogOut,
  ShieldCheck,
} from "lucide-react";

import {
  AnimatePresence,
  motion,
} from "framer-motion";

import { navigationItems } from "../../config/navigation";
import { useAuth } from "../../hooks/useAuth";
import UserAvatar from "../ui/UserAvatar";

interface HeaderProps {
  onOpenSidebar: () => void;
}

export default function Header({
  onOpenSidebar,
}: HeaderProps) {
  const { user, logout } = useAuth();
  const location = useLocation();

  const [menuOpen, setMenuOpen] = useState(false);

  const menuRef = useRef<HTMLDivElement>(null);

  const currentPage =
    navigationItems.find(
      (item) =>
        location.pathname === item.path ||
        location.pathname.startsWith(`${item.path}/`),
    )?.label ?? "Workspace";

  useEffect(() => {
    if (!menuOpen) return;

    function handleOutsideClick(event: PointerEvent) {
      if (
        event.target instanceof Node &&
        !menuRef.current?.contains(event.target)
      ) {
        setMenuOpen(false);
      }
    }

    function handleEscape(event: KeyboardEvent) {
      if (event.key === "Escape") {
        setMenuOpen(false);
      }
    }

    document.addEventListener(
      "pointerdown",
      handleOutsideClick,
    );

    document.addEventListener(
      "keydown",
      handleEscape,
    );

    return () => {
      document.removeEventListener(
        "pointerdown",
        handleOutsideClick,
      );

      document.removeEventListener(
        "keydown",
        handleEscape,
      );
    };
  }, [menuOpen]);

  return (
    <header className="sticky top-0 z-30 flex h-20 shrink-0 items-center justify-between gap-4 border-b border-divider bg-white px-4 sm:px-6 lg:px-8">
      <div className="flex min-w-0 items-center gap-3">
        <button
          type="button"
          onClick={onOpenSidebar}
          aria-label="Open navigation"
          className="rounded-lg p-2 text-muted hover:bg-surface hover:text-heading lg:hidden"
        >
          <Menu size={24} />
        </button>

        <nav
          aria-label="Breadcrumb"
          className="flex min-w-0 items-center gap-2 text-sm"
        >
          <span className="hidden text-muted sm:inline">
            Administration
          </span>

          <ChevronRight
            size={15}
            className="hidden shrink-0 text-muted sm:block"
          />

          <span className="truncate font-semibold text-heading">
            {currentPage}
          </span>
        </nav>
      </div>

      <div className="flex shrink-0 items-center gap-4">
        <div className="hidden items-center gap-1.5 rounded-full bg-green-50 px-3 py-1.5 text-xs font-medium text-success xl:flex">
          <ShieldCheck size={15} />
          Admin
        </div>

        <div
          ref={menuRef}
          className="relative"
        >
          <button
            type="button"
            aria-label="Administrator account menu"
            aria-expanded={menuOpen}
            aria-controls="administrator-account-menu"
            onClick={() => setMenuOpen((open) => !open)}
            className="flex items-center gap-2.5 rounded-xl p-1.5 transition hover:bg-surface"
          >
            <UserAvatar
              name={user?.fullName ?? "Administrator"}
              imageUrl={user?.profileImageUrl}
            />

            <div className="hidden max-w-40 text-left md:block">
              <p className="truncate text-sm font-semibold text-heading">
                {user?.fullName}
              </p>

              <p className="text-xs text-muted">
                Administrator
              </p>
            </div>

            <ChevronDown
              size={16}
              className={`text-muted transition-transform ${
                menuOpen ? "rotate-180" : ""
              }`}
            />
          </button>

          <AnimatePresence>
            {menuOpen && (
              <motion.div
                id="administrator-account-menu"
                initial={{ opacity: 0, y: -6 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -6 }}
                transition={{ duration: 0.15 }}
                className="absolute right-0 top-full mt-3 w-64 overflow-hidden rounded-xl border border-divider bg-white shadow-xl"
              >
                <div className="border-b border-divider p-4">
                  <p className="truncate text-sm font-semibold text-heading">
                    {user?.fullName}
                  </p>

                  <p className="mt-1 break-all text-xs text-muted">
                    {user?.email}
                  </p>
                </div>

                <div className="space-y-1 p-2">
                  <Link
                    to="/settings"
                    onClick={() => setMenuOpen(false)}
                    className="flex items-center gap-3 rounded-lg px-3 py-2.5 text-sm text-heading hover:bg-surface"
                  >
                    <Settings size={17} />
                    Account settings
                  </Link>

                  <button
                    type="button"
                    onClick={logout}
                    className="flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-sm text-danger hover:bg-red-50"
                  >
                    <LogOut size={17} />
                    Sign out
                  </button>
                </div>
              </motion.div>
            )}
          </AnimatePresence>
        </div>
      </div>
    </header>
  );
}