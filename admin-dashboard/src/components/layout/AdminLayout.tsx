import {
  useEffect,
  useRef,
  useState,
} from "react";

import {
  Outlet,
  useLocation,
} from "react-router-dom";

import {
  AnimatePresence,
  motion,
  useReducedMotion,
} from "framer-motion";

import Sidebar from "./Sidebar";
import Header from "./Header";

export default function AdminLayout() {
  const location = useLocation();

  const reducedMotion = useReducedMotion();

  const [sidebarOpen, setSidebarOpen] =
    useState(false);

  const contentRef = useRef<HTMLElement>(null);

  useEffect(() => {
    contentRef.current?.scrollTo({
      top: 0,
      behavior: "instant",
    });
  }, [location.pathname]);

  useEffect(() => {
    if (!sidebarOpen) return;

    function handleEscape(event: KeyboardEvent) {
      if (event.key === "Escape") {
        setSidebarOpen(false);
      }
    }

    function handleResize() {
      if (window.innerWidth >= 1024) {
        setSidebarOpen(false);
      }
    }

    document.addEventListener("keydown", handleEscape);
    window.addEventListener("resize", handleResize);

    return () => {
      document.removeEventListener(
        "keydown",
        handleEscape,
      );

      window.removeEventListener(
        "resize",
        handleResize,
      );
    };
  }, [sidebarOpen]);

  return (
    <div className="flex h-dvh overflow-hidden bg-surface">
      <div className="hidden h-full shrink-0 lg:block">
        <Sidebar />
      </div>

      <AnimatePresence>
        {sidebarOpen && (
          <div className="fixed inset-0 z-50 lg:hidden">
            <motion.button
              type="button"
              aria-label="Close navigation overlay"
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0 }}
              onClick={() => setSidebarOpen(false)}
              className="absolute inset-0 bg-black/45"
            />

            <motion.div
              initial={{
                x: reducedMotion ? 0 : "-100%",
              }}
              animate={{ x: 0 }}
              exit={{
                x: reducedMotion ? 0 : "-100%",
              }}
              transition={{
                duration: reducedMotion ? 0 : 0.22,
              }}
              className="absolute inset-y-0 left-0 shadow-2xl"
            >
              <Sidebar
                mobile
                onClose={() => setSidebarOpen(false)}
                onNavigate={() => setSidebarOpen(false)}
              />
            </motion.div>
          </div>
        )}
      </AnimatePresence>

      <div className="flex min-w-0 flex-1 flex-col">
        <Header
          onOpenSidebar={() => setSidebarOpen(true)}
        />

        <main
          ref={contentRef}
          className="min-h-0 flex-1 overflow-y-auto overflow-x-hidden"
        >
          <div className="mx-auto max-w-[1600px] p-4 sm:p-6 lg:p-8">
            <motion.div
              key={location.pathname}
              initial={
                reducedMotion
                  ? false
                  : { opacity: 0, y: 7 }
              }
              animate={{ opacity: 1, y: 0 }}
              transition={{
                duration: reducedMotion ? 0 : 0.2,
              }}
            >
              <Outlet />
            </motion.div>
          </div>
        </main>
      </div>
    </div>
  );
}