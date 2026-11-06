import { Outlet } from "react-router-dom";
import { Sidebar } from "@/features/sidebar/sidebar";

export function AppShell() {
  return (
    <div className="flex min-h-screen bg-page">
      <Sidebar />
      <main className="min-w-0 flex-1 px-10 pb-16 pt-12">
        <div className="mx-auto max-w-[1040px]">
          <Outlet />
        </div>
      </main>
    </div>
  );
}
