import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { checkDeliveryArea, OrderError, priceOrder } from '../src/pricing.js';

const restaurant = {
  id: 'r1', name: 'Test Kitchen', district: 'Kandy', minOrder: 800, deliveryFee: 120,
  menu: [{ id: 'd1', name: 'Rice', price: 500, sizes: [], addons: [] }],
};
const item = (qty) => [{ dishId: 'd1', qty, addonIds: [] }];

describe('minimum order', () => {
  it('refuses a cart below the kitchen’s minimum and says by how much', () => {
    assert.throws(
      () => priceOrder(restaurant, item(1)),
      (e) => e instanceof OrderError && e.status === 400 && e.code === 'below_minimum' && /at least Rs 800/.test(e.message) && /Rs 500/.test(e.message),
    );
  });

  it('accepts a cart at or above it, and counts the subtotal before any promo', () => {
    assert.equal(priceOrder(restaurant, item(2)).subtotal, 1000);
    assert.doesNotThrow(() => priceOrder({ ...restaurant, minOrder: 1000 }, item(2), 'YUM20'));
  });
});

describe('delivery area', () => {
  const area = (city) => () => checkDeliveryArea(restaurant, city);

  it('accepts the kitchen’s own district, however it is written', () => {
    for (const city of ['Kandy', 'kandy', ' Kandy ', 'Kandy City']) assert.doesNotThrow(area(city), city);
  });

  it('refuses another district with a message that names the right one', () => {
    assert.throws(
      area('Colombo'),
      (e) => e instanceof OrderError && e.status === 400 && e.code === 'out_of_area' && /delivers only in Kandy/.test(e.message),
    );
    assert.throws(area(''), OrderError);
    assert.throws(area(undefined), OrderError);
  });

  it('has nothing to check when a kitchen has no district', () => {
    assert.doesNotThrow(() => checkDeliveryArea({ ...restaurant, district: '' }, 'Anywhere'));
  });
});
