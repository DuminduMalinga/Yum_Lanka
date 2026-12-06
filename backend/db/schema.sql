-- YumLanka catalog. Safe to run more than once.
CREATE TABLE IF NOT EXISTS restaurants (
  id           text PRIMARY KEY,
  name         text NOT NULL,
  cuisine      text NOT NULL,
  cuisines     text[] NOT NULL DEFAULT '{}',
  categories   text[] NOT NULL DEFAULT '{}',
  image        text NOT NULL,
  rating       numeric(2,1) NOT NULL CHECK (rating BETWEEN 0 AND 5),
  reviews      integer NOT NULL CHECK (reviews >= 0),
  eta_minutes  integer NOT NULL CHECK (eta_minutes > 0),
  delivery_fee integer NOT NULL CHECK (delivery_fee >= 0),
  price_level  smallint NOT NULL CHECK (price_level BETWEEN 1 AND 4),
  min_order    integer NOT NULL CHECK (min_order >= 0),
  badge        text,
  district     text NOT NULL,
  province     text NOT NULL,
  area         text NOT NULL,
  address      text NOT NULL DEFAULT '',
  phone        text NOT NULL DEFAULT '',
  latitude     double precision NOT NULL,
  longitude    double precision NOT NULL,
  confidence   text NOT NULL CHECK (confidence IN ('high', 'medium', 'low')),
  source_url   text NOT NULL DEFAULT ''
);

CREATE INDEX IF NOT EXISTS restaurants_district_idx ON restaurants (district);

-- 'fictional' marks a made-up sample kitchen. Replaced (not added) so it can run more than once.
ALTER TABLE restaurants DROP CONSTRAINT IF EXISTS restaurants_confidence_check;
ALTER TABLE restaurants ADD CONSTRAINT restaurants_confidence_check
  CHECK (confidence IN ('high', 'medium', 'low', 'fictional'));

CREATE TABLE IF NOT EXISTS menu_items (
  id            text PRIMARY KEY,
  restaurant_id text NOT NULL REFERENCES restaurants (id) ON DELETE CASCADE,
  position      integer NOT NULL,
  section       text NOT NULL,
  name          text NOT NULL,
  description   text NOT NULL,
  price         integer NOT NULL CHECK (price > 0),
  image         text NOT NULL,
  spicy         boolean NOT NULL DEFAULT false,
  bestseller    boolean NOT NULL DEFAULT false,
  rating        numeric(2,1) NOT NULL CHECK (rating BETWEEN 0 AND 5),
  rating_count  integer NOT NULL CHECK (rating_count >= 0),
  sizes         jsonb NOT NULL DEFAULT '[]',
  addons        jsonb NOT NULL DEFAULT '[]'
);

CREATE INDEX IF NOT EXISTS menu_items_restaurant_idx ON menu_items (restaurant_id, position);

-- Orders are kept when the catalog is reloaded, so they copy restaurant details instead of referencing them.
CREATE TABLE IF NOT EXISTS orders (
  id                text PRIMARY KEY,
  access_token_hash text NOT NULL,
  pay_key_hash      text NOT NULL,
  restaurant_id     text NOT NULL,
  restaurant_name   text NOT NULL,
  restaurant_image  text NOT NULL,
  eta_minutes       integer NOT NULL,
  latitude          double precision,
  longitude         double precision,
  lines             jsonb NOT NULL,
  subtotal          integer NOT NULL CHECK (subtotal > 0),
  delivery_fee      integer NOT NULL CHECK (delivery_fee >= 0),
  service_fee       integer NOT NULL CHECK (service_fee >= 0),
  discount          integer NOT NULL CHECK (discount >= 0),
  total             integer NOT NULL CHECK (total > 0),
  promo_code        text,
  payment_method    text NOT NULL CHECK (payment_method IN ('cash', 'online')),
  payment_status    text NOT NULL CHECK (payment_status IN ('cod', 'pending', 'paid', 'cancelled', 'failed', 'chargedback')),
  payment_id        text,
  customer          jsonb NOT NULL,
  status            text NOT NULL DEFAULT 'placed',
  created_at        timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS users (
  id            text PRIMARY KEY,
  name          text NOT NULL,
  email         text NOT NULL UNIQUE,
  phone         text NOT NULL,
  password_hash text NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- Only a hash of each session token is stored.
CREATE TABLE IF NOT EXISTS sessions (
  token_hash text PRIMARY KEY,
  user_id    text NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  expires_at timestamptz NOT NULL
);

-- Google accounts have no password, and no phone until the user adds one.
ALTER TABLE users ADD COLUMN IF NOT EXISTS google_sub text UNIQUE;
ALTER TABLE users ALTER COLUMN password_hash DROP NOT NULL;

-- Saved data for each account.
CREATE TABLE IF NOT EXISTS addresses (
  id         text PRIMARY KEY,
  user_id    text NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  label      text NOT NULL,
  line       text NOT NULL,
  city       text NOT NULL,
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS addresses_user_idx ON addresses (user_id, created_at);

-- No reference to restaurants, so reloading the catalog doesn't erase anyone's favorites.
CREATE TABLE IF NOT EXISTS favorites (
  user_id       text NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  restaurant_id text NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, restaurant_id)
);

ALTER TABLE orders ADD COLUMN IF NOT EXISTS user_id text REFERENCES users (id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS orders_user_idx ON orders (user_id, created_at DESC);

-- When the customer asked for the food, or null for as soon as possible.
ALTER TABLE orders ADD COLUMN IF NOT EXISTS scheduled_for timestamptz;

-- When the status last changed. The app uses it to place the rider on the map.
ALTER TABLE orders ADD COLUMN IF NOT EXISTS status_changed_at timestamptz NOT NULL DEFAULT now();

-- The rider's last shared position while the order is on the way. One point, no history; it is
-- cleared whenever the order's status changes.
ALTER TABLE orders ADD COLUMN IF NOT EXISTS rider_lat double precision;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS rider_lng double precision;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS rider_at timestamptz;

-- Whether the user has shown they own their email: by Google, by an emailed code, or by resetting a password.
ALTER TABLE users ADD COLUMN IF NOT EXISTS email_verified boolean NOT NULL DEFAULT false;
UPDATE users SET email_verified = true WHERE google_sub IS NOT NULL AND NOT email_verified;

-- One live code per user and purpose ('verify' or 'reset'). Only a hash is stored.
CREATE TABLE IF NOT EXISTS email_codes (
  user_id    text NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  purpose    text NOT NULL CHECK (purpose IN ('verify', 'reset')),
  code_hash  text NOT NULL,
  expires_at timestamptz NOT NULL,
  attempts   integer NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, purpose)
);
