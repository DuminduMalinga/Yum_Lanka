// Reads the catalog and returns it in the same shape as assets/data/restaurants.json.

const RESTAURANT_COLUMNS = `
  id, name, cuisine, cuisines, categories, image, rating::float8 AS rating, reviews,
  eta_minutes AS "etaMinutes", delivery_fee AS "deliveryFee", price_level AS "priceLevel",
  min_order AS "minOrder", badge, district, province, area, address, phone,
  latitude, longitude, confidence, source_url AS "sourceUrl"`;

const MENU_COLUMNS = `
  id, restaurant_id AS "restaurantId", section, name, description, price, image, spicy,
  bestseller, rating::float8 AS rating, rating_count AS "ratingCount", sizes, addons`;

const withoutParentId = ({ restaurantId, ...item }) => item;

export async function listRestaurants(db, { district } = {}) {
  const filter = district ? 'WHERE lower(district) = lower($1)' : '';
  const { rows } = await db.query(
    `SELECT ${RESTAURANT_COLUMNS} FROM restaurants ${filter} ORDER BY rating DESC, name`,
    district ? [district] : [],
  );
  return rows;
}

export async function findRestaurant(db, id) {
  const { rows } = await db.query(`SELECT ${RESTAURANT_COLUMNS} FROM restaurants WHERE id = $1`, [id]);
  if (rows.length === 0) return null;
  const menu = await db.query(
    `SELECT ${MENU_COLUMNS} FROM menu_items WHERE restaurant_id = $1 ORDER BY position`,
    [id],
  );
  return { ...rows[0], menu: menu.rows.map(withoutParentId) };
}

export async function fullCatalog(db) {
  const [restaurants, menu] = await Promise.all([
    listRestaurants(db),
    db.query(`SELECT ${MENU_COLUMNS} FROM menu_items ORDER BY restaurant_id, position`),
  ]);
  const byRestaurant = Map.groupBy(menu.rows, (item) => item.restaurantId);
  return restaurants.map((r) => ({ ...r, menu: (byRestaurant.get(r.id) ?? []).map(withoutParentId) }));
}
