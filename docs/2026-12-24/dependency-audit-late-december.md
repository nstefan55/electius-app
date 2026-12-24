# Dependency audit, late December 2026

**Branch:** `chore/late-december-advisories` · **Version:** 0.9.91 → 0.9.92 · **Date:** 2026-12-24

## Trigger

`npm audit` on `main` reported **6 vulnerable packages: 1 critical, 4 high, 1 moderate**. With
`--omit=dev` the same six appear, because `better-auth` declares `vitest` as a peer dependency and
npm counts it as production. No code changed to cause this.

## Fixed by `npm audit fix` (in-range updates)

All six. `package.json` is unchanged; only the lockfile moved. No `--force`.

| Severity | Package | Advisory | Reachable here? | Now |
| --- | --- | --- | --- | --- |
| critical | `vite` 8.3.5 | GHSA-p4f5-76q4-ffq7, network-exposed dev server RCE | No. Only Vitest loads it, in the node environment, and no dev server is started | 8.4.6 |
| high | `better-auth` 1.7.14 | GHSA-q747-mqgr-4gh7, phone number claimed before verification | No. The `phoneNumber` plugin is not used | 1.7.32 |
| high | `es-toolkit` 1.52.0 | GHSA-mc5p-3gj7-h877, `compat.template` code injection | No. It comes in via recharts; nothing calls `template` | 1.54.0 |
| high | `mysql2` 3.24.3 | GHSA-f763-mv98-7rv9, SQL injection under `NO_BACKSLASH_ESCAPES` | No. The app uses Postgres; `mysql2` arrives with the `prisma` CLI and as a better-auth peer | 3.27.0 |
| moderate | `semver` | GHSA-rfgr-cjwv-66j6, ReDoS in range parsing | Build tooling only | 6.3.2 / 7.8.6 |

### `mysql2`: npm offered `--force`, which was not needed

`npm audit` labelled `mysql2` as needing `npm audit fix --force`, which would install
`prisma@8.0.1`, a major version. A plain `npm audit fix` fixed it anyway: the existing global
override `"mysql2": "^3.24.2"` already allows 3.27.0, and the override wins over Prisma's own range.
Never run `--force` here; read what it would install first.

## better-auth 1.7.14 → 1.7.32: internals re-checked

The app depends on a few better-auth internals that are not public API. All still hold on 1.7.32:

- `DELETE_TOKEN_PREFIX = "delete-account-"`: written at `update-user.mjs:331`, consumed at `:243`.
  The comment in `account-deletion.service.ts` now cites those lines and this version.
- `/delete-user/callback` still resolves the session **before** consuming the token, so a click
  without a session leaves the emailed link valid.
- `hooks.after` still runs when an endpoint fails, with `ctx.context.returned` set to the
  `APIError`, so the password-changed notice's `instanceof Error` guard is still needed and works.
- `emailAndPassword.onPasswordReset` is still called after a reset.
- Cookie names (`session_token`, `dont_remember`) and the 7-day session default are unchanged, so
  `/privacy` §F stays accurate.
- The runtime schema check better-auth runs before every auth request passes. Prisma 7's generated
  data model carries no `isRequired`, so that check cannot see a required column the library
  never writes. The schema contract test covers that case since 0.9.91.

## Other lockfile movement

Pulled in by the fixes above, all within declared ranges: `rolldown` 1.6.0 and its bindings (Vite),
`postcss` 8.5.35, `source-map-js` 1.3.0, `sql-escaper` 1.10.5 and `lru.min` 1.1.5 (`mysql2`),
`better-call` 1.4.6. `named-placeholders` was removed. One new package:
`napi-windows-process-start-time` 0.1.0, an optional, Windows-only Vite dependency published by a Vite
maintainer, with no install script.

Vite 8.4 also prints a new warning that `vitest.config.ts` uses ESM syntax under the CommonJS config
loader. It is informational; tests run unchanged.

## Verification

- `npm audit` 0 vulnerabilities; CI gate (`--omit=dev --audit-level=high`) exit 0; `npm ls --all`
  exit 0.
- Dev branch probe on 1.7.32: `signUpEmail` succeeds, `signInEmail` returns 200; test user removed.
- typecheck clean · lint 0 errors (7 known warnings) · 931 tests / 52 files · `next build` against the
  dev DB with `SENTRY_AUTH_TOKEN=""`; 8 static prerenders + `/results/[id]` ISR intact.

## Still open

`@better-auth/stripe` stays on 1.7.2 and keeps its own `@better-auth/core` 1.7.2 beside better-auth's
1.7.32. It is not flagged by the audit. Aligning it removes the second copy but changes billing
plugin code, so it is a separate change.
