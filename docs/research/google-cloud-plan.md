# Plan: Google Cloud, kept portable

Plan for [#205](https://github.com/n1k0blc/Workout-Tracker/issues/205), 2026-12-31. Costs and general comparison:
[gcp-azure-hosting.md](gcp-azure-hosting.md). Nothing here is deployed or tested. Google facts come from search-tool
summaries of the linked pages.

**Accepted by the product owner on 2026-12-31:** Google Cloud; the app stays containerized and can move to another provider
at will; one Cloud Run service in Belgium with sleeping containers to start; staging on Google; a small database without
an SLA; Google backups plus a nightly copy on the Pi. The remaining details are still proposals.

## The portability rule

The app consists of two standard container images and one PostgreSQL database, and knows its surroundings only through
environment variables. The full stack must keep starting with Docker Compose. That is the test that it can still move.

| Allowed: replaceable | Not allowed in app code |
|---|---|
| Cloud Run running plain images | Google SDKs or Google-specific request handling |
| Cloud SQL as plain PostgreSQL, reached by `DATABASE_URL` | IAM database login, Google-only database features |
| Google scheduler starting a container command | Job logic that lives in the scheduler |
| Google Secret Manager filling environment variables | Reading secrets through Google's API |
| User accounts and login staying in our own API | Google or Firebase login as the only way in |

## Setup

- **Region:** Belgium, `europe-west1`. Cheaper price tier, and domain mapping is offered there [1][2].
- **One Cloud Run service with two containers.** The website receives all traffic and forwards `/api` to the API over
  `localhost`. Containers in one instance share a network, and only the website is reachable from outside [3]. This
  needs no load balancer and keeps the API private. Maximum one instance, so the in-memory rate limits stay correct.
- **Database:** Cloud SQL, PostgreSQL 16 as today, `db-g1-small` for production. Cloud Run connects through a socket
  path [4], which should fit in `DATABASE_URL`; to be tested with both the app and Prisma migrations.
- **Two one-off container jobs from the API image:** `prisma migrate deploy` before each release, and the expired-cycle
  sweep on a schedule.
- **Staging:** the same service with its own `db-f1-micro` database.
- **Cloudflare** stays in front. Its proxy can block Google's certificate setup; users report that switching DNS to
  "DNS only" until the certificate is issued solves it [5]. Certificate renewal behind the proxy needs a check.

## Code changes

1. **Forward `/api` at runtime.** `next.config.ts` disables its rewrite in production. The target must come from an
   environment variable at runtime (`localhost` on Cloud Run, `backend` in Compose), so the image fits both.
2. **Stop baking the domain into the website image.** `NEXT_PUBLIC_API_URL` is a build argument, so each domain needs its
   own image today. Building with `/api` gives one image for every environment. No page, layout or route file was found
   that calls the API client on the server, and the CSP code already accepts a relative address.
3. **Make `trust proxy` configurable.** `main.ts` trusts exactly one hop. With Cloudflare, Google and the website in
   front, the API would see a proxy as the client, and **all users would share one login rate limit**. The right value
   must be measured on staging and must not let clients fake their address.
4. **Move the hourly sweep to a command** in the API image. An API that sleeps does not run timers.
5. **Publish images from CI.** CI already builds both on amd64 but does not publish them.

## Backups and leaving

- Google: 7 days of automated backups and point-in-time restore, the Enterprise edition defaults [6]. Not confirmed for
  shared-core databases.
- Independent copy: a nightly `pg_dump` stored outside Google. The Pi fetches it, reusing `backup.sh`'s 30-day
  rotation. Costs nothing extra and survives losing the Google account.
- Restore test: load the latest dump into the Compose stack, start the app, log in. Once before go-live, then every
  three months. This also proves the app can leave Google.
- **Leaving:** dump the database, start the same images elsewhere, restore, switch DNS.

## Moving the data from the Pi

1. Rehearse on staging with a copy of the Pi's database. Imports go through a storage bucket as plain SQL; older Google
   docs exclude ownership and permission statements [7], so dump with `--no-owner --no-acl`.
2. Announce a short maintenance window. Stop the Pi's API so nothing is written.
3. Dump, import, compare row counts per table, log in and check a workout.
4. Switch DNS. Keep the Pi's database untouched for two weeks.
5. Going back is safe only until the first new write on Google; after that, dump Google's database back to the Pi.

## Cost

| Setup | USD per month, rough, before tax |
|---|---|
| Production + staging, both sleep when idle | about $37 |
| Production warm + staging asleep | about $57 |

## Order of work

1. Code changes 1-5 -> verify: the Compose stack still runs, with one website image for any domain.
2. Staging on Google -> verify: login, `/api`, rate limit per user, migrations, sweep; measure the first-visit wait.
3. Backup and restore test -> verify: the dump runs in Compose on another machine.
4. Data rehearsal, then production -> verify: row counts match.

## Sources

1. https://docs.cloud.google.com/run/docs/locations
2. https://docs.cloud.google.com/run/docs/mapping-custom-domains
3. https://docs.cloud.google.com/run/docs/deploying and https://docs.cloud.google.com/run/docs/container-contract
4. https://docs.cloud.google.com/sql/docs/postgres/connect-run
5. https://www.tyolab.com/blog/2026/05/12-cloud-run-domain-mappings-with-cloudflare-why-your-ssl-is-stuck/
6. https://docs.cloud.google.com/sql/docs/postgres/backup-recovery/backups and
   https://docs.cloud.google.com/sql/docs/postgres/backup-recovery/configure-pitr
7. https://docs.cloud.google.com/sql/docs/postgres/import-export/import-export-sql and
   https://cloud.google.com/solutions/cloning-a-postgresql-database-on-compute-engine
