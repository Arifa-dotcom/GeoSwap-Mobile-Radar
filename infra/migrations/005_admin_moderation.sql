ALTER TABLE users
    ADD COLUMN IF NOT EXISTS profile_picture_path VARCHAR(255);

CREATE INDEX IF NOT EXISTS idx_users_geo_location
    ON users USING GIST (geo_location);

ALTER TABLE listings
    DROP CONSTRAINT IF EXISTS listings_listing_status_check;

ALTER TABLE listings
    ADD CONSTRAINT listings_listing_status_check
        CHECK (listing_status IN ('Available', 'Reserved', 'Swapped', 'Removed'));

CREATE TABLE IF NOT EXISTS listing_reports (
    report_id SERIAL PRIMARY KEY,
    listing_id INTEGER REFERENCES listings(item_id) ON DELETE SET NULL,
    reporter_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    reason TEXT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Open'
        CHECK (status IN ('Open', 'Resolved')),
    reviewed_by INTEGER REFERENCES users(user_id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    resolved_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_listing_reports_status_created
    ON listing_reports (status, created_at);

CREATE INDEX IF NOT EXISTS idx_listing_reports_listing
    ON listing_reports (listing_id);
