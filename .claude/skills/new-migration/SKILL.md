---
name: new-migration
description: Create an Alembic migration for course-service safely. Use when adding or changing tables, columns, indexes, enums or constraints.
---

# New Alembic migration

Read first: `docs/Data_Model.md` (conventions + migration rules).

1. Update the ORM model in `app/modules/<module>/models.py` (typed `Mapped[...]`, `mapped_column`).
2. Update the table in `docs/Data_Model.md` in the same change.
3. Generate: `cd apps/backend && uv run alembic revision --autogenerate -m "<verb> <thing>"`.
4. **Read the generated file and fix it.** Autogenerate misses or mangles enums, server defaults, partial indexes,
   `numeric` precision and `jsonb` defaults. Write data migrations explicitly, in batches.
5. Stay backward compatible for one release: add nullable → backfill → enforce NOT NULL in a later migration.
6. `downgrade()` must really undo the change (not `pass`).
7. Test: `uv run pytest tests/test_migrations.py -q` (upgrade → downgrade → upgrade on an empty DB).
8. Once committed, the file is frozen: the `protect_files` hook blocks edits. Fix forward with a new revision.
