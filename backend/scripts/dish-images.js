// Matches files in assets/images/dishes to dishes by name.

export const FOLDER = 'assets/images/dishes/';

// When a dish has several files, the first format listed wins.
const FORMATS = ['webp', 'png', 'svg'];
const FILE_NAME = new RegExp(`^([a-z0-9_]+)\\.(${FORMATS.join('|')})$`);

/** `nuga-gama--chicken-rice` is drawn by `chicken_rice.webp` (or .png or .svg). */
export const imageKey = (dishId) => dishId.split('--')[1].replaceAll('-', '_');

/**
 * Points each dish that has a file at it, changing `catalog` in place.
 * Nothing is guessed: unusable names, and dishes left pointing at a removed file, are reported.
 */
export function applyDishImages(catalog, fileNames) {
  const best = new Map();
  const unmatched = [];
  const keys = new Set(catalog.restaurants.flatMap((r) => r.menu.map((dish) => imageKey(dish.id))));

  for (const name of fileNames) {
    const [, key, format] = FILE_NAME.exec(name) ?? [];
    if (!keys.has(key)) {
      unmatched.push(name);
      continue;
    }
    const current = best.get(key);
    if (!current || FORMATS.indexOf(format) < FORMATS.indexOf(current.split('.').pop())) best.set(key, name);
  }

  const present = new Set(fileNames.map((name) => FOLDER + name));
  const missing = new Set();
  let changed = 0;
  for (const restaurant of catalog.restaurants) {
    for (const dish of restaurant.menu) {
      const file = best.get(imageKey(dish.id));
      if (file) {
        if (dish.image !== FOLDER + file) changed++;
        dish.image = FOLDER + file;
      } else if (dish.image.startsWith(FOLDER) && !present.has(dish.image)) {
        missing.add(dish.image);
      }
    }
  }
  return { matched: best.size, total: keys.size, changed, unmatched, missing: [...missing] };
}
