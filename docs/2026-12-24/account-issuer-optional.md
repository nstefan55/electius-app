# Account.issuer made optional — new accounts could not be created

**Branch:** `fix/account-issuer-optional` · **Version:** 0.9.90 → 0.9.91 · **Date:** 2026-12-24

## Symptom

Every new account failed to insert:

```
Invalid `prisma.account.create()` invocation
Argument `issuer` is missing.
```

That covers email/password registration and a user's **first** Google sign-in, since both create an
`accounts` row. Existing users could still sign in. Found while checking a later better-auth bump;
reproduced on the dev branch with both 1.7.14 and 1.7.32.

## Cause

better-auth 1.7.0–1.7.2 required an `issuer` column on `account`. We added it as `NOT NULL` with a
backfill (`20260831124324_add_account_issuer`), because without it 1.7.2 refused every credential
sign-in.

better-auth **1.7.3 removed the field again** ("Accounts are recognized by `providerId` and
`accountId`, as in 1.6", 1.7 upgrade guide). From then on the library never writes `issuer`, so a
required Prisma field turns every account insert into a validation error.

`main` moved from better-auth 1.7.2 to 1.7.14 in the October audit (`5f3ea3c`, 2026-10-29), so the
failure dates from that deploy.

## Why the contract test did not catch it

`src/lib/auth/better-auth-schema.test.ts` exists for exactly this class of drift, but it had two
blind spots:

1. **It tested the wrong copy of the library.** It imported `@better-auth/core/db` from the top of
   `node_modules`. `@better-auth/stripe` 1.7.2 keeps that copy at **1.7.2**, while `better-auth`
   carries its own nested core at the version actually running (1.7.14, now 1.7.32). The test was
   checking a schema the app no longer used.
2. **It only checked one direction:** "every field better-auth declares exists on our model". A field
   *we* require and the library *never writes* was invisible to it.

## The fix

- `prisma/schema.prisma`: `issuer String` → `issuer String?`.
- Migration `20261224100029_make_account_issuer_optional`:
  `ALTER TABLE "accounts" ALTER COLUMN "issuer" DROP NOT NULL;` — the upgrade guide's PostgreSQL
  step. Existing values stay; nothing reads them. We never created the guide's
  `account_issuer_accountId_uidx` index (our key is `@@unique([providerId, accountId])`), so there is
  no index to drop and no auth pause is needed for the cutover. The change is instant and works with
  the code already deployed, which matters because the Vercel build command applies migrations on
  every push to `main`.
- The contract test now:
  - resolves `@better-auth/core/db` **from `better-auth`'s own location** (`createRequire` on
    `node_modules/better-auth/package.json`), so it always checks the core that runs, whatever npm
    hoists;
  - adds the reverse check: every field our model requires on insert (not optional, no `@default`,
    no `@updatedAt`, not a relation) must be one better-auth declares;
  - drops the old "Account carries issuer" assertion, which now pinned the bug.

Dropping the column entirely is also allowed by the guide. It was not done here: it is
irreversible, and the migration runs unattended on deploy.

## Verification

- Probe on the dev branch (`auth.api.signUpEmail` → `signInEmail`, test user removed afterwards):
  before the fix `Argument issuer is missing`; after it `issuer = null`, sign-in **200**. Run on
  better-auth **1.7.14** (the version on `main`) and 1.7.32.
- Mutations on the contract test:
  - `issuer` required again → fails `'Account' requires on insert only fields better-auth writes`;
  - the old static import with `issuer` required → **passes**, which is the blind spot that let the
    October bump through.
- `prisma migrate status` up to date (18 migrations); `prisma migrate diff` against the schema is
  empty.
- typecheck clean · lint 0 errors (7 known warnings) · 931 tests / 52 files · `next build` against the
  dev DB with `SENTRY_AUTH_TOKEN=""`; 8 static prerenders + `/results/[id]` ISR intact.

## Still open

`@better-auth/stripe` is on 1.7.2 and pins its own `@better-auth/core` 1.7.2, so two copies of core
are installed. Aligning it to the `better-auth` version would leave one copy; it changes billing
plugin code, so it is a separate change.
