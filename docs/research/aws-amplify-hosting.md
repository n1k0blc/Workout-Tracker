# Can AWS Amplify host production and staging?

Research for [#205](https://github.com/n1k0blc/Workout-Tracker/issues/205), 2026-12-31.

**Evidence quality:** AWS's pages could not be opened directly from the research environment. AWS facts below come from
search-tool summaries of the linked pages, not from reading the full pages. Re-check anything marked *unconfirmed* before
relying on it. Prices are USD list prices; whether tax is included was not established.

## Answer

Partly. The relaunched Amplify ("Gen 3", December 2026) fits the Next.js frontend, Postgres and staging, for a flat
$20/month. It has no documented way to run the NestJS API, so moving there means re-platforming the API.
Recommendation: do not use it for this launch; stay with a single EU VPS.

## Which Amplify

| | New Amplify (Gen 3) | Older Amplify Hosting |
|---|---|---|
| EU regions | Ireland, London, Stockholm (London is outside the EU). Not Frankfurt. [1][2] | Includes Frankfurt [3] |
| Next.js | 15.5.15+, 16.2+ recommended; we run 16.4.5 [4] | Older docs say 12-15; 16 *unconfirmed* |
| NestJS / Node server | Adapters only for Astro, Next.js, Nuxt, SvelteKit. AWS advises leaving Express apps on the older Hosting. [5][6] | Node server on port 3000 through `deploy-manifest.json`; Express documented, NestJS *unconfirmed* [7] |
| Postgres | Included, PostgreSQL 17, one database per branch [8] | Not included |
| Price | $0 / $20 / $45 flat [9] | Pay per use [10] |

## Fit with this repo (new Amplify)

- **API.** It must either run inside the Next.js app (a catch-all route handing requests to Nest; needs a prototype) or
  on another service. Requests are capped at 60 s, 2,048 MB and 6 MB per body [11].
- **Routing.** Today Cloudflare sends `/api` to the backend. Amplify's own routes do not proxy to external URLs [6].
- **Hourly job.** `autoCompleteExpiredCyclesSweep` uses in-process `@Cron`, which needs an always-running process. It
  would need an external trigger; no native Gen 3 scheduler was found (*unconfirmed*).
- **Database login.** AWS documents IAM tokens lasting up to an hour instead of a stored password [8].
  `PrismaService` and `prisma.config.ts` both use one static `DATABASE_URL`, so runtime and migrations need changes.
- **Migrations.** `prisma migrate deploy` runs at container start today and would become a deploy step.
- **Data move.** We run PostgreSQL 16, Amplify 17. Whether `pg_restore` works is *unconfirmed*.
- **Idle database.** It sleeps after 5 idle minutes and wakes "in seconds" [12]; the first request afterwards is slow.
- **Backups.** Automatic with point-in-time restore, production branch only. A paused backend loses its automated
  backups and keeps one final snapshot [13].
- **Architecture.** The arm64 staging-mirror argument disappears, since the Pi would no longer resemble production.

## Costs per month

| Setup | Cost | Notes |
|---|---|---|
| New Amplify Pro, production only | $20 | Plus API hosting if it does not run inside Next.js |
| New Amplify Pro, production + staging | $20 | Staging is a branch with its own database, sharing the allowance |
| New Amplify Pro, production; Pi as staging | $20 | Saves nothing, and staging no longer resembles production |
| Either, plus a Lightsail container for the API | from $27 | From $7 per container [14]; a second one for staging makes it from $34 |
| Older Hosting + Lightsail Postgres | about $30 | Encrypted database starts at $30; the $15 tier is unencrypted [14]. Hosting usage should be near zero at our size |
| Older Hosting + Lightsail Postgres, staging too | about $60 | Second encrypted database; about $45 with an unencrypted staging one |
| Lightsail VPS, existing Docker setup | $12 (2 GB) / $24 (4 GB) | Frankfurt offered [15]; its exact price *unconfirmed* |
| For comparison: Hetzner | €10.99 (CAX21) / €16.99-19.99 (CPX22) | Net; both showed "currently unavailable" on 2026-12-31 |

**Is the Pro allowance enough?** Pro includes 100 vCPU-hours, 300 BCU-hours and 10 GB database storage [9]. An awake
database uses at least 0.5 BCU [12]:

- An hourly job that wakes it for 5 minutes: 730 h x 5/60 x 0.5 = about 30 BCU-hours per environment. Fits.
- One database awake all month: 730 x 0.5 = 365 BCU-hours, 65 over, $6.50 at $0.10.
- Two awake all month: 730 BCU-hours, 430 over, $43. A frequent health check that touches the database causes this.

Overage is off by default, so exceeding an allowance **pauses the app** rather than billing [9]. The free Basic plan
pauses until the next month, which rules it out for production.

## Data protection

- The contracting party for European accounts is Amazon Web Services EMEA SARL (Luxembourg). The data processing
  addendum applies automatically. AWS commits to keep customer data in the chosen region except where needed to provide
  the service or to comply with law [16].
- The parent is a US company, and Amazon Web Services, Inc. is the data importer under the standard contractual clauses.
  That is weaker than Hetzner on #205's "nothing leaves the EU" test.
- Where Amplify keeps CDN copies, logs and login data was not found. **An EU region alone does not prove the claim.**

## Follow-up: containers on AWS

An AWS sales chat (pasted by the product owner, 2026-12-31) confirmed that Amplify does not run arbitrary containers. It
described Gen 2, not Gen 3, and suggested App Runner or ECS Fargate.

- **App Runner is not an option.** Several third-party sources report it closed to new customers on 2026-04-30, with ECS
  Express Mode as the recommended replacement [17].
- **ECS Express Mode** has no surcharge; Fargate and a load balancer are billed, and services can share the load
  balancer [18]. One secondary source says at least one task always runs, so it does not sleep [19].

| Item (USD per month, 730 h) | Estimate |
|---|---|
| Two Fargate tasks (website, API), 0.25 vCPU / 0.5 GB each, US East rates [19] | about $18 |
| Load balancer, before traffic (third party) [19] | about $22 |
| RDS PostgreSQL `db.t4g.micro` Frankfurt, $0.019/h, + 20 GB at $0.137 (third party) [20] | about $17 |
| **Production** | **about $57** |
| **Production + staging**, sharing the load balancer | **about $91** |

Public IP, registry, log and tax costs are excluded. Whether the smallest task size is enough was not tested.

## Not established

Commercial-use terms per plan, per-seat pricing, where logs and CDN data live, `pg_restore` support, NestJS on either
Amplify, and a native scheduler.

## Sources

1. https://aws.amazon.com/about-aws/whats-new/2026/11/reintroducing-aws-amplify-for-web-apps/
2. https://docs.aws.amazon.com/amplify/latest/userguide/quotas-chapter.html
3. https://docs.aws.amazon.com/general/latest/gr/amplify.html and
   https://github.com/aws-amplifygen3/amplifygen3/issues/178 (user-filed)
4. https://docs.aws.amazon.com/amplify/latest/userguide/ssr-supported-features.html
5. https://docs.aws.amazon.com/amplify/latest/userguide/server-side-rendering-amplify.html
6. https://docs.aws.amazon.com/amplify/latest/userguide/migrate-app.html and
   https://docs.aws.amazon.com/amplify/latest/userguide/amplify-gen3-vs-amplify-hosting.html
7. https://docs.aws.amazon.com/amplify/latest/userguide/ssr-deployment-specification.html
8. https://docs.aws.amazon.com/amplify/latest/userguide/backend-database.html
9. https://docs.aws.amazon.com/amplify/latest/userguide/pricing.html
10. https://aws.amazon.com/amplify/amplifyhosting/
11. https://docs.aws.amazon.com/amplify/latest/userguide/quotas-chapter.html
12. https://aws.amazon.com/amplify/pricing/
13. https://docs.aws.amazon.com/amplify/latest/userguide/disaster-recovery-resiliency.html
14. https://aws.amazon.com/lightsail/pricing/
15. https://docs.aws.amazon.com/lightsail/latest/userguide/amazon-lightsail-bundles.html and
    https://aws.amazon.com/lightsail/faq/
16. https://aws.amazon.com/compliance/eu-data-protection/ and
    https://docs.aws.amazon.com/whitepapers/latest/navigating-gdpr-compliance/in-detail.html
17. https://encore.dev/articles/end-of-app-runner and
    https://kkm-mako.com/en/blog/articles/aws-app-runner-end-of-new-customers/
18. https://docs.aws.amazon.com/en_en/AmazonECS/latest/developerguide/express-service-overview.html
19. https://dev.to/abhijais1/aws-app-runner-alternatives-ecs-express-mode-and-where-else-to-run-your-container-23mp and
    https://meteorops.com/blog/ecs-vs-eks (which post gave which figure was not verified)
20. https://sparecores.com/database/aws/db.t4g.micro and https://tools.getfinops.cloud/rds-cost-calculator/
