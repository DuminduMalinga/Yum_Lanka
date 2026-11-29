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
