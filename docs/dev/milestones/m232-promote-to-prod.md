# M232 — Promote to prod (approved)

**Phase:** Dev/Prod environments (M227–M233, ADR-187)
**Depends on:** M231
**Parallel:** Wave 3
**Status:** Todo
**Size:** M

---

## Scope

- **Workflow `promote-prod.yml`** (`workflow_dispatch`, input: a commit SHA or the latest dev-deployed commit):
  1. Checks the commit passed CI and is deployed on dev.
  2. Shows a summary: functions changed, rules diff, index changes, Remote Config diff.
  3. Waits for **owner approval** (GitHub Environment `production`, with you as required reviewer).
  4. Deploys the same commit to **roavvy-prod**.
  5. Tags `backend-vYYYY.MM.DD-N` and writes release notes.
- **Index order:** deploy indexes first and wait for them to build before functions that need them.
- **Remote Config:** promotion is a separate approved step via the `rc-sync.sh diff/import` script, never automatic.
- **Rollback:** a `rollback-prod.yml` job redeploys a previous tag. The runbook covers functions and rules; Firestore data is never rolled back automatically.
- **Hotfix path:** branch from the prod tag → PR → CI → dev → promote (same gate).

## Definition of done

- [ ] One promotion and one rollback rehearsed end to end (with a no-op change).
