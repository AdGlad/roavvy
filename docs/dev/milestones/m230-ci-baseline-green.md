# M230 — CI baseline green

**Phase:** Dev/Prod environments (M227–M233, ADR-187)
**Depends on:** —
**Parallel:** Wave 1 (parallel with M227, M229)
**Status:** Todo
**Size:** S

---

## Scope

Promotion needs a trustworthy gate; CI on `main` is red today.
- Pin `image` (4.11.0 fails to compile: `decodeLazy`), or commit the pubspec.lock files for apps (recommended for apps).
- Clear the `dart format` backlog (~107 files) in one mechanical commit, or scope the check to changed files.
- Integration tests job green; add the design_forge, design_forge_render, design_studio, design_lab and functions (jest) jobs.
- Make the checks **required** on `main` (branch protection).

## Definition of done

- [ ] All CI jobs green on main; branch protection requires them.
