CREATE TABLE IF NOT EXISTS users (
    user_id SERIAL PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    phone_number VARCHAR(20) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    home_address TEXT NOT NULL,
    profile_status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (profile_status IN ('Pending', 'Verified', 'Suspended')),
    account_role VARCHAR(20) NOT NULL DEFAULT 'User'
        CHECK (account_role IN ('User', 'DEO', 'Admin')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT users_phone_exactly_11_digits
        CHECK (phone_number ~ '^[0-9]{11}$')
);

CREATE TABLE IF NOT EXISTS listings (
    item_id SERIAL PRIMARY KEY,
    owner_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    title VARCHAR(150) NOT NULL,
    description TEXT NOT NULL,
    category VARCHAR(50) NOT NULL,
    item_condition VARCHAR(30) NOT NULL,
    geo_location GEOGRAPHY(Point, 4326) NOT NULL,
    image_path_1 VARCHAR(255) NOT NULL,
    image_path_2 VARCHAR(255) NOT NULL,
    desired_exchange TEXT,
    listing_status VARCHAR(20) NOT NULL DEFAULT 'Available'
        CHECK (listing_status IN ('Available', 'Reserved', 'Swapped')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT listings_description_length CHECK (char_length(description) > 20)
);

CREATE TABLE IF NOT EXISTS transactions (
    trans_id SERIAL PRIMARY KEY,
    sender_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    receiver_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    item_a_id INTEGER NOT NULL REFERENCES listings(item_id) ON DELETE RESTRICT,
    item_b_id INTEGER NOT NULL REFERENCES listings(item_id) ON DELETE RESTRICT,
    trans_status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (trans_status IN ('Pending', 'Accepted', 'Declined', 'Completed', 'Cancelled')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT transactions_distinct_participants CHECK (sender_id <> receiver_id),
    CONSTRAINT transactions_distinct_items CHECK (item_a_id <> item_b_id)
);

CREATE TABLE IF NOT EXISTS chat_messages (
    msg_id SERIAL PRIMARY KEY,
    trans_id INTEGER NOT NULL REFERENCES transactions(trans_id) ON DELETE CASCADE,
    sender_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    sent_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS admin_logs (
    log_id SERIAL PRIMARY KEY,
    actor_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE RESTRICT,
    target_user_id INTEGER REFERENCES users(user_id) ON DELETE SET NULL,
    target_item_id INTEGER REFERENCES listings(item_id) ON DELETE SET NULL,
    action_taken VARCHAR(100) NOT NULL,
    reason TEXT NOT NULL,
    logged_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS watchlists (
    watchlist_id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    keyword VARCHAR(100),
    category VARCHAR(50),
    radius_meters INTEGER NOT NULL DEFAULT 10000
        CHECK (radius_meters > 0),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT watchlists_keyword_or_category CHECK (
        keyword IS NOT NULL OR category IS NOT NULL
    )
);

CREATE TABLE IF NOT EXISTS match_history (
    match_id SERIAL PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    listing_id INTEGER NOT NULL REFERENCES listings(item_id) ON DELETE CASCADE,
    watchlist_id INTEGER REFERENCES watchlists(watchlist_id) ON DELETE SET NULL,
    distance_meters DOUBLE PRECISION NOT NULL CHECK (distance_meters >= 0),
    matched_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    notification_sent BOOLEAN NOT NULL DEFAULT FALSE,
    notification_sent_at TIMESTAMPTZ
);

