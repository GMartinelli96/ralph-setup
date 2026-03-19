// RALPH In-App Report Button
// Copy to your components directory.
// Renders a floating button that opens a report form.
// Customize styles to match your design system.

"use client";

import { useState } from "react";

type ReportType = "bug" | "feedback" | "suggestion";

function getContext() {
  return {
    route: typeof window !== "undefined" ? window.location.pathname : "",
    environment: process.env.NEXT_PUBLIC_APP_ENV ?? "development",
    appVersion: process.env.NEXT_PUBLIC_APP_VERSION,
    browser: typeof navigator !== "undefined" ? navigator.userAgent : undefined,
    timestamp: new Date().toISOString(),
    error: typeof window !== "undefined"
      ? (window as any).__LAST_ERROR__?.message
      : undefined,
  };
}

export function ReportButton() {
  const [open, setOpen] = useState(false);
  const [type, setType] = useState<ReportType>("bug");
  const [desc, setDesc] = useState("");
  const [status, setStatus] = useState<"idle" | "sending" | "sent" | "error">("idle");

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setStatus("sending");

    try {
      const res = await fetch("/api/report", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ type, description: desc, context: getContext() }),
      });

      if (res.ok) {
        setStatus("sent");
        setDesc("");
        setTimeout(() => { setOpen(false); setStatus("idle"); }, 2000);
      } else {
        setStatus("error");
      }
    } catch {
      setStatus("error");
    }
  }

  if (!open) {
    return (
      <button
        onClick={() => setOpen(true)}
        className="fixed bottom-4 right-4 z-50 rounded-full bg-violet-600 px-4 py-2 text-sm text-white shadow-lg hover:bg-violet-700 transition-colors"
        aria-label="Report a problem"
      >
        Report
      </button>
    );
  }

  return (
    <div className="fixed bottom-4 right-4 z-50 w-80 rounded-lg border bg-white p-4 shadow-xl dark:bg-zinc-900 dark:border-zinc-700">
      <div className="flex items-center justify-between mb-3">
        <h3 className="font-semibold text-sm">Report a problem</h3>
        <button onClick={() => setOpen(false)} className="text-zinc-400 hover:text-zinc-600">&times;</button>
      </div>

      <form onSubmit={submit} className="space-y-3">
        <select
          value={type}
          onChange={(e) => setType(e.target.value as ReportType)}
          className="w-full rounded border px-2 py-1.5 text-sm dark:bg-zinc-800 dark:border-zinc-600"
        >
          <option value="bug">Bug</option>
          <option value="feedback">Feedback</option>
          <option value="suggestion">Suggestion</option>
        </select>

        <textarea
          value={desc}
          onChange={(e) => setDesc(e.target.value)}
          placeholder="Describe the issue..."
          required
          minLength={10}
          rows={4}
          className="w-full rounded border px-2 py-1.5 text-sm dark:bg-zinc-800 dark:border-zinc-600"
        />

        <p className="text-xs text-zinc-400">
          This creates an internal ticket. No personal data is collected.
        </p>

        <button
          type="submit"
          disabled={status === "sending" || status === "sent"}
          className="w-full rounded bg-violet-600 py-1.5 text-sm text-white hover:bg-violet-700 disabled:opacity-50 transition-colors"
        >
          {status === "sending" ? "Sending..." : status === "sent" ? "Sent!" : "Submit"}
        </button>
      </form>
    </div>
  );
}
