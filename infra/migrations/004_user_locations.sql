ALTER TABLE users
    ADD COLUMN IF NOT EXISTS geo_location GEOGRAPHY(Point, 4326),
    ADD COLUMN IF NOT EXISTS location_updated_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_users_geo_location
    ON users USING GIST (geo_location);
