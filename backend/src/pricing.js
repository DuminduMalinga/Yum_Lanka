// Prices an order from the database's menu. Amounts sent by the app are never trusted.

export const SERVICE_FEE = 250;
export const PROMO = { code: 'YUM20', rate: 0.2, cap: 500 };

export class OrderError extends Error {
  constructor(message, status = 400) {
    super(message);
    this.status = status;
  }
}

/** @param restaurant from findRestaurant(), with its menu. @param items [{dishId, qty, sizeId, addonIds, note}] */
export function priceOrder(restaurant, items, promoCode) {
  const menu = new Map(restaurant.menu.map((dish) => [dish.id, dish]));
  const lines = items.map((item) => {
    const dish = menu.get(item.dishId);
    if (!dish) throw new OrderError('A dish in your cart is no longer on this menu', 409);

    const size = item.sizeId == null ? null : dish.sizes.find((s) => s.id === item.sizeId);
    if (size === undefined || (dish.sizes.length > 0 && size === null)) {
      throw new OrderError(`Choose an available size for ${dish.name}`, 409);
    }

    const addonIds = [...new Set(item.addonIds)];
    const addons = addonIds.map((id) => dish.addons.find((a) => a.id === id));
    if (addons.includes(undefined)) throw new OrderError(`An extra for ${dish.name} is no longer available`, 409);

    const price = dish.price + (size?.price ?? 0) + addons.reduce((total, a) => total + a.price, 0);
    const options = [size?.label, ...addons.map((a) => a.label), item.note].filter(Boolean).join(' · ');
    return { dishId: dish.id, name: dish.name, qty: item.qty, price, options };
  });

  const subtotal = lines.reduce((total, line) => total + line.price * line.qty, 0);
  const promo = promoCode === PROMO.code ? PROMO.code : null;
  const discount = promo ? Math.min(Math.round(subtotal * PROMO.rate), PROMO.cap) : 0;
  const deliveryFee = restaurant.deliveryFee;
  return {
    lines, subtotal, deliveryFee, serviceFee: SERVICE_FEE, discount, promoCode: promo,
    total: subtotal + deliveryFee + SERVICE_FEE - discount,
  };
}
