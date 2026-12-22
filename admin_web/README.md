# GeoSwap moderation portal

The static DEO/Admin console reviews pending accounts, open listing reports, active listings, and audit entries.

## Run with Docker Compose

From the repository root, copy `.env.example` to `.env`, set non-placeholder secrets, and start the services:

```powershell
docker compose --env-file .env -f infra/docker-compose.yml up --build
```

Open `http://localhost:8081`. The console authenticates through the backend at `/api`.

The Postgres image runs SQL files in `infra/migrations/` only when initializing an empty database volume. For an existing volume, apply any unapplied migrations (including `004_user_locations.sql` and `005_admin_moderation.sql`) manually before using the portal.

## Moderator accounts

There is deliberately no public endpoint that grants elevated roles. Create or promote a trusted staff account out of band after registering it:

```sql
UPDATE users
SET account_role = 'Admin', profile_status = 'Verified'
WHERE phone_number = 'STAFF_PHONE_NUMBER';
```

Use `DEO` instead of `Admin` for an operator account. The portal accepts only these roles.
