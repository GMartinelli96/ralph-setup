# In-App Reporting

Optional add-on: a "Report Bug" button in your app that creates GitHub Issues automatically.

## Architecture

```
User clicks "Report" in app
    → Form collects description + type
    → App auto-captures: route, browser, errors, timestamp
    → POST /api/report (server-side)
    → GitHub API creates issue with labels
    → Bot validates issue quality
    → Team reviews and optionally assigns to RALPH
```

## Installation

```bash
bash ~/ralph-setup/install.sh --extras
# Select "Install in-app reporting components" when prompted
```

This copies:
- `report-button.tsx` → your components directory
- `route.ts` → your API routes directory

## Configuration

### Environment Variables

```
# Add to .env.local and Vercel deployment:
GH_ISSUE_TOKEN=ghp_...               # PAT with 'repo' scope
NEXT_PUBLIC_APP_ENV=production        # or "development"
NEXT_PUBLIC_APP_VERSION=1.0.0         # optional
```

### route.ts

Edit the copied file to set:
- `GITHUB_OWNER` — your org/account name
- `GITHUB_REPO` — your repository name
- Authentication — replace the placeholder with your auth system

### report-button.tsx

Add to your layout:

```tsx
import { ReportButton } from "@/components/report-button";

export default function Layout({ children }) {
  return (
    <>
      {children}
      <ReportButton />
    </>
  );
}
```

## Rate Limiting

The default `route.ts` template does **not** include rate limiting. On Vercel serverless, in-memory rate limiting (e.g., `new Map()`) resets on every cold start and is ineffective.

For production, add rate limiting with [Upstash Ratelimit](https://github.com/upstash/ratelimit):

```bash
npm install @upstash/ratelimit @upstash/redis
```

See the TODO comment in the generated `route.ts` for implementation guidance.

## Dev vs Production

| Aspect | Development | Production |
|---|---|---|
| Auto-captured data | Everything (stack trace, state) | Route, browser, timestamp only |
| Label | `dev-report` | `user-report` |
| Auto-label `ralph` | Yes (if bot validates) | Never (needs human triage) |
| Rate limit | None by default | Add Upstash Ratelimit |

## GDPR Notes

- No PII captured automatically
- Anonymous user IDs only
- User chooses what to write in description
- Issues stored in private GitHub repo
- Display notice: "Creates internal development ticket"
