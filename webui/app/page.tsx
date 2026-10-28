"use client";

import { useEffect, useState } from "react";

interface User {
  id: string;
  name: string;
  created_at: string;
}

interface ApiResponse<T> {
  success: boolean;
  data?: T;
  error?: { message: string; status: number };
}

export default function Home() {
  const [users, setUsers] = useState<User[]>([]);
  const [status, setStatus] = useState<string>("checking...");
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    Promise.all([
      fetch("/health/ready").then((r) => r.json()),
      fetch("/api/v1/users").then((r) => r.json() as Promise<ApiResponse<User[]>>),
    ])
      .then(([healthJson, usersJson]) => {
        setStatus(healthJson?.status ?? "unknown");
        if (usersJson?.success && usersJson.data) {
          setUsers(usersJson.data);
        }
      })
      .catch((err: Error) => {
        setError(err.message);
        setStatus("offline");
      });
  }, []);

  return (
    <div className="flex flex-col flex-1 items-center justify-center bg-zinc-50 font-sans dark:bg-zinc-950 p-6">
      <main className="flex w-full max-w-2xl flex-col gap-6 rounded-2xl border border-zinc-200 bg-white p-8 shadow-sm dark:border-zinc-800 dark:bg-zinc-900">
        <div className="flex flex-col gap-2">
          <span className="inline-flex w-fit items-center rounded-full bg-zinc-100 px-3 py-1 text-xs font-medium text-zinc-800 dark:bg-zinc-800 dark:text-zinc-200">
            Next.js + Rust (Axum / Tokio) Template
          </span>
          <h1 className="text-3xl font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
            Full-Stack Single-Binary Starter
          </h1>
          <p className="text-sm text-zinc-600 dark:text-zinc-400">
            Static Next.js export (<code className="font-mono">webui/out</code>) embedded into a Rust Axum musl binary via <code className="font-mono">rust-embed</code>.
          </p>
        </div>

        <div className="rounded-xl border border-zinc-200 bg-zinc-50 p-4 dark:border-zinc-800 dark:bg-zinc-950">
          <div className="flex items-center justify-between mb-3">
            <span className="text-xs font-mono uppercase tracking-wider text-zinc-500">
              GET /api/v1/users &amp; /health/ready
            </span>
            <span className="rounded-full bg-emerald-100 px-2.5 py-0.5 text-xs font-medium text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300">
              {status}
            </span>
          </div>

          {error && (
            <p className="text-sm text-red-600 dark:text-red-400">
              API unreachable ({error}) — start with <code className="font-mono">make run</code>
            </p>
          )}

          {!error && users.length > 0 && (
            <ul className="divide-y divide-zinc-200 dark:divide-zinc-800 text-sm">
              {users.map((u) => (
                <li key={u.id} className="flex items-center justify-between py-2">
                  <span className="font-medium text-zinc-900 dark:text-zinc-100">{u.name}</span>
                  <span className="font-mono text-xs text-zinc-500">{u.id}</span>
                </li>
              ))}
            </ul>
          )}
        </div>
      </main>
    </div>
  );
}
