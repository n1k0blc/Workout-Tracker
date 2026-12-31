# Google Cloud vs Azure for production and staging

Research for [#205](https://github.com/n1k0blc/Workout-Tracker/issues/205), 2026-12-31. Companion to
[aws-amplify-hosting.md](aws-amplify-hosting.md). The product owner accepted a US-owned provider with data stored in an EU region, which
relaxes the ticket's "nothing leaves the EU" test.

**Evidence quality:** facts come from search-tool summaries of the linked pages, not from reading the pages in full.
**Rates are mostly US list prices or have no stated region**, and some Google pages were old copies. Totals are our
arithmetic, before tax, and must be re-run in each provider's calculator for the chosen EU region before committing.

## Recommendation

Google Cloud: Cloud Run for the website and API, Cloud SQL for Postgres, in Belgium (`europe-west1`) or the Netherlands
(`europe-west4`). Both are in the cheaper Cloud Run price tier; Frankfurt is not [1]. Azure fits technically at least as
well, but the price of its cheapest database is in doubt.

## Fit with this repo

| | Google Cloud | Azure |
|---|---|---|
| Containers | Cloud Run | Container Apps |
| Image architecture | x86 documented for jobs [2]; arm64 for services *not checked* | x86 only, per a 2024 Microsoft Q&A answer [3] |
| Hourly job | Cloud Scheduler, $0.10 per job per month, with a free tier [4] | Built-in cron jobs, evaluated in UTC [5] |
| `/api` routing | Load balancer (extra cost, *not priced*), or proxy `/api` through Next.js | Built-in path routing; public preview in April 2025, current status *unconfirmed* [6] |
| Custom domain | Domain mapping is a preview with limited availability [7] | Free managed certificate; a Cloudflare CNAME in between blocks issuance [6] |
| Database backups | Region selectable [8]; retention *not checked* | 7-35 days, point-in-time restore, free up to provisioned storage size [9] |
| EU data | At rest in the chosen region, in use within the EU; metadata excluded [8] | EU Data Boundary covers regional services; Azure Resource Manager may store some data outside it [10] |

Work needed on either:

- Build x86 images. The Pi builds arm64, so it would no longer mirror production.
- Replace the in-process hourly `@Cron` with a scheduled job if the API can scale to zero.
- Move `prisma migrate deploy` from container start to a deploy step.
- Rate limits use the throttler's default in-memory store, so they count per instance. Capping the API at one instance
  avoids that at our size.
- Decide how Cloudflare sits in front. `next.config.ts` deliberately disables the `/api` rewrite in production today.

## Building blocks

Month = 730 hours = 2,628,000 seconds.

| Item | Rate | Month |
|---|---|---|
| Cloud Run, asleep when idle | 180,000 vCPU-s, 360,000 GiB-s, 2M requests free [11] | about $0 |
| Cloud Run, one warm container, 1 vCPU / 0.5 GiB idle | $0.0000025 per vCPU-s and per GiB-s [11] | $6.57 + $3.29 = about $10 |
| Cloud SQL `db-f1-micro` + 10 GB | $0.0105/h, $0.17/GB [12] | $9.37 |
| Cloud SQL `db-g1-small` + 10 GB | $0.035/h, $0.17/GB [12] | $27.25 |
| Cloud SQL 1 dedicated vCPU, 3.75 GiB, 10 GB | about $0.0413/vCPU-h, $0.007/GiB-h (third party) [13] | about $51 |
| Container Apps, asleep when idle | Same free grant as Cloud Run [14] | about $0 |
| Container Apps, one warm container, 0.5 vCPU / 1 GiB idle | $0.000003 per vCPU-s and per GiB-s (third party) [15] | $3.94 + $7.88 = about $12 |
| Azure Postgres B1ms + 32 GB | about $15 (third party) [16], $0.115/GiB | about $19 |
| Azure Container Registry Basic | $0.167/day [17] | about $5 |

32 GB is assumed to be Azure's minimum disk; not confirmed.

## Monthly totals

| Setup | Google Cloud | Azure |
|---|---|---|
| Production, containers sleep when idle | about $27 | about $24 |
| Production, website and API kept warm | about $47 | about $48 |
| Production + staging, all containers sleep | about $37 | about $43 |
| Production warm + staging asleep | about $57 | about $67 |

Google: `db-g1-small` for production, `db-f1-micro` for staging, load balancer and image storage excluded. Azure: B1ms
for each. Stopping a staging database when unused saves its compute cost [9].

## Risks

- **Google's small databases have no SLA.** `db-f1-micro` and `db-g1-small` are shared-core, and Google advises against
  them for production [18]. A dedicated core brings production to about $51 asleep or $71 warm.
- **Azure's small database may get dearer.** Users report notices that B1ms is being moved to a newer series, whose
  smallest size they list at €34.26 against €13.24 today [19]. No official confirmation was found.
- **Cold starts.** With containers asleep, the first visit wakes the website and then the API. Not measured.

## Not established

EU-region rates for either database, load balancer price, arm64 on Cloud Run services, Cloud SQL backup prices and
retention, and each provider's processing agreement and contracting entity.

## Sources

1. https://docs.cloud.google.com/run/docs/locations
2. https://docs.cloud.google.com/docs/compute-area/batch-processing
3. https://learn.microsoft.com/en-us/answers/questions/1485305/unable-to-deploy-images-to-azure-container-app
4. https://cloud.google.com/scheduler/pricing
5. https://learn.microsoft.com/en-us/azure/container-apps/jobs
6. https://learn.microsoft.com/en-us/azure/container-apps/rule-based-routing-custom-domain and
   https://learn.microsoft.com/en-us/azure/container-apps/custom-domains-managed-certificates
7. https://docs.cloud.google.com/run/docs/mapping-custom-domains
8. https://docs.cloud.google.com/assured-workloads/docs/data-residency and
   https://docs.cloud.google.com/sql/docs/mysql/locations
9. https://learn.microsoft.com/en-us/azure/postgresql/backup-restore/concepts-backup-restore
10. https://learn.microsoft.com/en-us/privacy/eudb/eu-data-boundary-learn and
    https://learn.microsoft.com/en-us/privacy/eudb/eu-data-boundary-temporary-partial-transfers
11. https://cloud.google.com/run/pricing
12. https://cloud.google.com/sql/pricing
13. https://leanopstech.com/blog/cloud-sql-pricing/ and https://enterpricey.com/google/cloud-sql/pricing
14. https://learn.microsoft.com/en-us/azure/container-apps/billing
15. https://gregale.dev/articles/azure-container-apps-vs-app-service
16. https://www.bytebase.com/dbcost/azure-flexible/instance/B1ms/ and
    https://czlytech.com/en/news/azure-postgresql-flexible-server-cost-2026.html
17. https://learn.microsoft.com/lt-lt/azure/container-registry/container-registry-skus
18. https://docs.cloud.google.com/sql/docs/postgres/instance-settings
19. https://learn.microsoft.com/en-us/answers/questions/6098598/azure-database-for-postgresql-flexible-server-new
