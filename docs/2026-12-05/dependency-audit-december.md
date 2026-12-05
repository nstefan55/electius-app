# Dependency audit, December 2026

**Branch:** `chore/december-audit-advisories` · **Version:** 0.9.89 → 0.9.90 · **Date:** 2026-12-05

## Trigger

`npm audit` on `main` reported **15 advisories: 1 critical, 4 high, 10 moderate**, and the CI gate
(`npm audit --omit=dev --audit-level=high`) failed on the committed lockfile. No code changed to
cause this. Every advisory was published between 2026-10-30 and 2026-12-04 against versions that
were already installed.

A plain `npm audit fix` cleared seven of them inside the declared ranges. The other eight stayed,
and `npm audit fix` cannot fix them, because in both cases no release inside the range the parent
package declares contains the fix.

## Fixed by `npm audit fix` (in-range updates)

| Severity | Package | Advisory | Now |
| --- | --- | --- | --- |
| critical | `cross-spawn` | GHSA-ghv9-86vm-4v8m, GHSA-m6qr-m48x-3xhh, GHSA-w3gc-668g-rf8f (Windows command/argument injection) | 7.1.2 |
| high | `ws` | GHSA-37g9-w4hg-h9qr (pong DoS) | 8.23.1 |
| moderate | `next` | seven advisories incl. GHSA-7qx7-33qx-rqx2 (SVG rejection bypass in image optimization) and the `use cache` disclosures | 16.5.0 |
| moderate | `terser` | GHSA-6jpm-p5cq-9q44 (sourcemap `sourcesContent` leak) | 5.51.4 |
| moderate | `typescript-eslint` chain | via `minimatch` | 8.74.0 |
| moderate | `glob` | GHSA-3g3m-2fjr-6pw4 (AbortSignal bypass) | 13.0.7 |

Next 16.5.0 adds the `@next/safe-image-optimization` native packages, which is the image-optimizer
fix. The app sets no `images` config and allows no SVG, so it was not reachable here.

## Not fixable by `npm audit fix`, and why

### `effect` (high) — GHSA-7589-6fvf-x4pw

Path: `prisma` 7.10.1 → `@prisma/config` 7.10.1 → `effect` **3.20.0**.

`@prisma/config` pins `effect` to the exact version `3.20.0`, and 7.10.1 is the newest Prisma 7
release. The fix is `effect` 3.22.1. The only "fix" npm offers is `prisma` 6.12.0, a major
downgrade, which is what `npm audit fix --force` would install. Never run it.

The bug is a ReDoS in `Schema.TemplateLiteral`. `@prisma/config` does not use `TemplateLiteral`
(it uses `Struct`, `String`, `optional` and `decodeUnknownEither` to read `prisma.config.ts`), and
its input is our own config file, so it was not reachable. It is still a `high` in a production
dependency, which is what failed the CI gate.

### `glob` + `minimatch` (moderate) — GHSA-qxr8-q827-836c, GHSA-c6wh-w8c3-cv3g, GHSA-g3hv-75wg-m249, GHSA-c859-jr93-m5j4

Path: `@sentry/nextjs` 10.76.2 → `@sentry/bundler-plugins` 10.76.2 → `glob` **13.0.7** → `minimatch` **10.2.6**.

The Sentry 10 line declares `glob: ^13.0.6`, and glob 13 has no fixed release (13.0.7 is still
affected). The fixes are glob 14.0.6 and minimatch 11.0.8, and glob 14 is the first glob that
depends on minimatch 11. Sentry made exactly this move in its 11 line
(`@sentry/bundler-plugins` 11.x declares `glob: ^14.0.6`), so npm's suggestion is a major upgrade
of `@sentry/nextjs`.

Sentry uses glob at build time to find source maps to upload and, because
`deleteSourcemapsAfterUpload: true` is set, to delete the `.map` files afterwards. The patterns
come from Sentry's own code, not from users, so it was not reachable.

## The fix

Two scoped `overrides` in `package.json`, plus aligning Prisma's packages:

```json
"@prisma/config": { "effect": "^3.22.1" },
"@sentry/bundler-plugins": { "glob": "^14.0.6" }
```

- Each override is **scoped to the one parent** that pins the vulnerable version, so it cannot move
  `effect` or `glob` for anything else in the tree.
- The glob range is the one Sentry 11 itself declares.
- `@prisma/client` and `@prisma/adapter-neon` moved 7.10.0 → 7.10.1 to match the `prisma` CLI,
  which `npm audit fix` had moved alone. Prisma expects the CLI and the client to be the same version.

Resolved: `effect` 3.22.6, `glob` 14.0.7, `minimatch` 11.0.10, `path-scurry` 3.0.3. No range in
`dependencies` or `devDependencies` changed.

### Why glob 14 is safe for Sentry

glob 14 changed how `ignore` patterns that start with `/` are rooted, and Sentry passes absolute
`ignore` patterns. Sentry's wrapper calls only `glob(patterns, { absolute, nodir, ...options })`.
To check it, Sentry's exported `getBuildPluginOptions` was called with this app's real options
(`widenClientFileUpload`, `deleteSourcemapsAfterUpload`) for all five build tools, with and without
the after-compile hook, over a fixture `.next` tree in a folder with a space in its name. glob 13.0.7
and glob 14.0.7 returned **identical** file lists in all 15 comparisons, the delete set matched only
`.map` files, and the `ignore` list still dropped the framework chunk.

## Verification

- `npm audit`: **0 vulnerabilities**. CI gate (`--omit=dev --audit-level=high`): exit 0.
- `prisma validate`, `prisma generate` (client 7.10.1) and `prisma migrate status` against the
  development branch: all pass. Loading `prisma.config.ts` runs `effect`'s schema decoder, so this
  is the path the override touches.
- `npm run typecheck` clean · `npm run lint` 0 errors (7 known warnings) · **928 tests / 52 files**.
- `npm run build` on Next 16.5.0 against the development database with `SENTRY_AUTH_TOKEN=""`:
  passes. The eight static prerenders and the `/[locale]/results/[id]` ISR route are unchanged.

## Remove the overrides when

- **`effect`:** a Prisma release pins `effect` ≥ 3.22.1 (check `npm view @prisma/config@<v> dependencies.effect`).
- **`glob`:** `@sentry/nextjs` moves to the 11 line, which already declares `glob: ^14.0.6`.

An override that outlives its reason keeps forcing a version the parent never asked for. Run
`npm ls effect glob` after either upgrade and drop the entry once the parent resolves the fixed
version on its own.
