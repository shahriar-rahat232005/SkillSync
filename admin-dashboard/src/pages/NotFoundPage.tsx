import { Link } from "react-router-dom";

import {
  Compass,
  ArrowLeft,
} from "lucide-react";

import EmptyState from "../components/ui/EmptyState";

export default function NotFoundPage() {
  return (
    <section className="rounded-2xl border border-divider bg-white">
      <EmptyState
        icon={Compass}
        title="Page not found"
        description="The administration page you requested does not exist or is no longer available."
        actions={
          <Link
            to="/dashboard"
            className="flex items-center gap-2 rounded-xl bg-primary px-5 py-3 text-sm font-semibold text-white hover:bg-primary-dark"
          >
            <ArrowLeft size={17} />
            Return to dashboard
          </Link>
        }
      />
    </section>
  );
}