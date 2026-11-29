# M231 — Auto-deploy backend to dev on merge

**Phase:** Dev/Prod environments (M227–M233, ADR-187)
**Depends on:** M230, M227, M229
**Parallel:** Wave 2
**Status:** Todo
**Size:** S–M

---

## Scope

- A GitHub Actions workflow `deploy-dev.yml`: on push to `main` (after CI passes), deploy Functions, Firestore rules + indexes and Storage rules to **roavvy-dev**.
- **Auth:** Google Workload Identity Federation (no JSON keys in GitHub), with a deployer service account per project that has least-privilege roles.
- Only deploys changed targets (functions / rules / indexes) to keep runs fast; a concurrency group stops overlapping deploys.
- `.firebaserc` default becomes **dev**. A local `firebase deploy` can no longer hit prod by accident: a predeploy guard refuses a prod deploy unless `ROAVVY_PROMOTE=1` is set.

## Definition of done

- [ ] A merge to main shows up on roavvy-dev within minutes; a local prod deploy without the guard is refused.
