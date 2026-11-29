import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { applyDishImages, imageKey } from '../scripts/dish-images.js';

const catalog = () => ({
  restaurants: ['a', 'b'].map((id) => ({
    menu: [
      { id: `${id}--chicken-rice`, image: 'assets/images/rice_curry.svg' },
      { id: `${id}--faluda`, image: 'assets/images/drink.svg' },
    ],
  })),
});
const images = (c) => c.restaurants.flatMap((r) => r.menu.map((d) => d.image));

describe('dish images', () => {
  it('names a file after the dish', () => {
    assert.equal(imageKey('nuga-gama--chicken-rice'), 'chicken_rice');
  });

  it('updates the dish on every menu and leaves the others alone', () => {
    const c = catalog();
    const result = applyDishImages(c, ['chicken_rice.png']);
    assert.deepEqual(images(c), [
      'assets/images/dishes/chicken_rice.png', 'assets/images/drink.svg',
      'assets/images/dishes/chicken_rice.png', 'assets/images/drink.svg',
    ]);
    assert.deepEqual([result.matched, result.total, result.changed], [1, 2, 2]);
  });

  it('prefers WebP over PNG whatever the order, and is safe to run twice', () => {
    const c = catalog();
    applyDishImages(c, ['faluda.webp', 'faluda.png']);
    assert.equal(images(c)[1], 'assets/images/dishes/faluda.webp');
    assert.equal(applyDishImages(c, ['faluda.png', 'faluda.webp']).changed, 0);
  });

  it('reports misspelled names and unsupported types', () => {
    const files = ['chiken_rice.png', 'Faluda.png', 'faluda.jpg'];
    assert.deepEqual(applyDishImages(catalog(), files).unmatched, files);
  });

  it('reports a removed file that menus still use', () => {
    const c = catalog();
    applyDishImages(c, ['faluda.png']);
    assert.deepEqual(applyDishImages(c, []).missing, ['assets/images/dishes/faluda.png']);
  });
});
