CREATE INDEX IF NOT EXISTS idx_listings_geo_location
    ON listings USING GIST (geo_location);

CREATE INDEX IF NOT EXISTS idx_listings_status
    ON listings (listing_status);

CREATE INDEX IF NOT EXISTS idx_listings_owner
    ON listings (owner_id);

CREATE INDEX IF NOT EXISTS idx_transactions_sender
    ON transactions (sender_id);

CREATE INDEX IF NOT EXISTS idx_transactions_receiver
    ON transactions (receiver_id);

CREATE INDEX IF NOT EXISTS idx_transactions_status
    ON transactions (trans_status);

CREATE INDEX IF NOT EXISTS idx_chat_messages_transaction
    ON chat_messages (trans_id, sent_at);

CREATE INDEX IF NOT EXISTS idx_admin_logs_actor
    ON admin_logs (actor_id);

CREATE INDEX IF NOT EXISTS idx_admin_logs_target_user
    ON admin_logs (target_user_id);

CREATE INDEX IF NOT EXISTS idx_watchlists_user_active
    ON watchlists (user_id, active);

CREATE INDEX IF NOT EXISTS idx_watchlists_category
    ON watchlists (category);

CREATE INDEX IF NOT EXISTS idx_match_history_user
    ON match_history (user_id, matched_at DESC);

