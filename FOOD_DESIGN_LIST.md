# Food design list

54 dishes across 25 restaurant menus. Design each dish once; every menu that serves it uses the same picture.

## Photo specs

- **Style:** realistic food photos.
- **Rights:** use your own images, or ones whose licence lets you use them. This repository is on GitHub, so the licence must also allow sharing the file there. Don't copy photos from delivery apps or restaurant pages.
- **Format:** WebP (smaller) or PNG. JPG isn't picked up, partly because it can't be transparent.
- **Size:** square, 800 × 800 px.
- **Background:** transparent. Cut out the dish with its plate or bowl, so it works on the dark and light themes.
- **Framing:** keep the whole dish inside the middle 85%, because small thumbnails crop the edges.
- **Consistency:** use the same camera angle and lighting direction for every dish.
- **File size:** aim for under 150 KB each. The connect command warns above 300 KB.
- **Check:** view each one at about 68 px (the cart size).

## Add your photos

1. Save each file in `assets/images/dishes/` with the name below. A `.png` name works in place of `.webp`.
2. Connect them:
   ```
   npm --prefix backend run images:apply
   ```
3. Restart the app with the sample data (`flutter run`) to check them. A full restart is needed, not hot reload.
4. To show them when using the API, also reload the database. This replaces the catalog tables in Neon:
   ```
   npm --prefix backend run db:load
   ```
5. Commit the photos together with the updated `restaurants.json` and `seed.sql`.

You can add photos a few at a time. Dishes without one keep their current drawing.

## Start here

These 16 dishes appear on the most menus (7 or more).

1. Fresh Lime Juice: `lime_juice.webp` (21 menus)
2. Chicken Fried Rice: `fried_rice.webp` (16 menus)
3. Devilled Chicken: `devilled_chicken.webp` (13 menus)
4. Chicken Kottu: `chicken_kottu.webp` (12 menus)
5. Watalappan: `watalappan.webp` (12 menus)
6. Chicken Rice & Curry: `chicken_rice.webp` (10 menus)
7. Fish Rice & Curry: `fish_rice.webp` (10 menus)
8. Ice Cream (2 scoops): `ice_cream.webp` (10 menus)
9. Ceylon Milk Tea: `milk_tea.webp` (9 menus)
10. Cheese Chicken Kottu: `cheese_kottu.webp` (8 menus)
11. Vegetable Rice & Curry: `veg_rice.webp` (8 menus)
12. Chicken Noodles: `noodles.webp` (7 menus)
13. Crispy Chicken Burger: `burger.webp` (7 menus)
14. Egg Hoppers (2): `egg_hoppers.webp` (7 menus)
15. Faluda: `faluda.webp` (7 menus)
16. French Fries: `fries.webp` (7 menus)

## All dishes

Tick a box when the design is done.

### Drinks (7)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Fresh Lime Juice | `lime_juice.webp` | Freshly squeezed lime, served sweet or salted. | 21 | drink.svg |
| [ ] | Ceylon Milk Tea | `milk_tea.webp` | Strong Ceylon tea with milk. | 9 | drink.svg |
| [ ] | Faluda | `faluda.webp` | Rose syrup, milk, basil seeds and ice cream. | 7 | drink.svg |
| [ ] | King Coconut | `king_coconut.webp` | Chilled thambili. | 5 | drink.svg |
| [ ] | Iced Coffee | `coffee.webp` | Cold coffee with milk. | 4 | drink.svg |
| [ ] | Sweet Lassi | `lassi.webp` | Chilled yoghurt drink. | 3 | drink.svg |
| [ ] | Wood Apple Juice | `wood_apple.webp` | Blended wood apple with jaggery. | 3 | drink.svg |

### Rice & noodles (4)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Chicken Fried Rice | `fried_rice.webp` | Wok-fried rice with chicken, egg and spring onion. | 16 | rice_curry.svg |
| [ ] | Chicken Noodles | `noodles.webp` | Stir-fried noodles with chicken and vegetables. | 7 | rice_curry.svg |
| [ ] | Seafood Fried Rice | `seafood_rice.webp` | Fried rice with prawns, cuttlefish and fish. | 6 | rice_curry.svg |
| [ ] | Vegetable Fried Rice | `veg_fried_rice.webp` | Wok-fried rice with seasonal vegetables. | 3 | rice_curry.svg |

### Devilled & grill (1)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Devilled Chicken | `devilled_chicken.webp` | Crispy chicken tossed with onion, capsicum and chilli paste. | 13 | devilled.svg |

### Desserts (5)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Watalappan | `watalappan.webp` | Kithul jaggery and coconut custard with cashews. | 12 | dessert.svg |
| [ ] | Ice Cream (2 scoops) | `ice_cream.webp` | Choice of two flavours. | 10 | dessert.svg |
| [ ] | Curd & Treacle | `curd_treacle.webp` | Buffalo curd with kithul treacle. | 5 | dessert.svg |
| [ ] | Chocolate Brownie | `brownie.webp` | Warm brownie with ice cream. | 4 | dessert.svg |
| [ ] | Payasam | `payasam.webp` | Sweet milk pudding with sago and cashews. | 3 | dessert.svg |

### Kottu (3)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Chicken Kottu | `chicken_kottu.webp` | Chopped godamba roti tossed on the hot plate with chicken curry, egg and leeks. | 12 | kottu.svg |
| [ ] | Cheese Chicken Kottu | `cheese_kottu.webp` | Chicken kottu finished with melted cheese. | 8 | kottu.svg |
| [ ] | Vegetable Kottu | `veg_kottu.webp` | Roti, cabbage, carrot and leeks chopped on the hot plate. | 5 | kottu.svg |

### Rice & curry (5)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Chicken Rice & Curry | `chicken_rice.webp` | Rice with chicken curry, dhal, mallung and two vegetable curries. | 10 | rice_curry.svg |
| [ ] | Fish Rice & Curry | `fish_rice.webp` | Rice with fish curry, pol sambol and vegetables. | 10 | rice_curry.svg |
| [ ] | Vegetable Rice & Curry | `veg_rice.webp` | Rice with dhal and a selection of vegetable curries. | 8 | rice_curry.svg |
| [ ] | Chicken Lamprais | `lamprais.webp` | Stock rice, chicken curry and sambols baked in a banana leaf. | 6 | rice_curry.svg |
| [ ] | Vegetarian Thali | `veg_thali.webp` | Rice with sambar, rasam, vegetable curries and appalam. | 2 | rice_curry.svg |

### Hoppers & roti (6)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Egg Hoppers (2) | `egg_hoppers.webp` | Crisp-edged hoppers with a soft egg in the centre. | 7 | hoppers.svg |
| [ ] | Parotta (2) | `parotta.webp` | Flaky layered flatbread. | 3 | hoppers.svg |
| [ ] | Pittu with Coconut Milk | `pittu.webp` | Steamed rice-flour and coconut pittu. | 3 | hoppers.svg |
| [ ] | String Hopper Set | `string_hoppers.webp` | String hoppers with kiri hodi and pol sambol. | 3 | hoppers.svg |
| [ ] | Plain Hoppers (4) | `plain_hoppers.webp` | Light, lacy rice-flour hoppers. | 1 | hoppers.svg |
| [ ] | Pol Roti with Lunu Miris | `pol_roti.webp` | Coconut roti with onion and chilli sambol. | 1 | hoppers.svg |

### Western (6)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Crispy Chicken Burger | `burger.webp` | Fried chicken fillet with lettuce and house sauce. | 7 | burger.svg |
| [ ] | Beef Burger | `beef_burger.webp` | Grilled patty with cheese, pickles and sauce. | 4 | burger.svg |
| [ ] | Chicken Pasta | `pasta.webp` | Pasta with chicken in a creamy sauce. | 4 | rice_curry.svg |
| [ ] | Chicken Pizza | `pizza.webp` | Chicken, onion, chilli and mozzarella. | 4 | pizza.svg |
| [ ] | Club Sandwich | `sandwich.webp` | Chicken, egg, tomato and lettuce on toast, with chips. | 4 | burger.svg |
| [ ] | Margherita Pizza | `veg_pizza.webp` | Tomato, mozzarella and basil. | 4 | pizza.svg |

### Short eats (3)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | French Fries | `fries.webp` | Salted potato fries. | 7 | burger.svg |
| [ ] | Fish Rolls (3) | `rolls.webp` | Crumbed rolls with a spiced fish filling. | 4 | dessert.svg |
| [ ] | Vegetable Samosa (3) | `samosa.webp` | Pastry parcels with spiced vegetables. | 1 | dessert.svg |

### Seafood (4)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Devilled Prawns | `devilled_prawns.webp` | Prawns tossed with onion, capsicum and chilli. | 6 | devilled.svg |
| [ ] | Hot Butter Cuttlefish | `cuttlefish.webp` | Crisp cuttlefish with chilli, onion and butter. | 6 | devilled.svg |
| [ ] | Grilled Seer Fish | `grilled_fish.webp` | Seer fish steak with salad and chips. | 3 | devilled.svg |
| [ ] | Jaffna Crab Curry | `crab_curry.webp` | Crab cooked in a roasted spice gravy. | 3 | devilled.svg |

### Curries (2)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Fish Curry | `fish_curry.webp` | Fish simmered in a spiced coconut gravy. | 5 | devilled.svg |
| [ ] | Paneer Butter Masala | `paneer.webp` | Paneer in a mild tomato and butter gravy. | 3 | devilled.svg |

### Biryani (3)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Chicken Biryani | `chicken_biryani.webp` | Spiced basmati rice with chicken, fried onions and egg. | 5 | biryani.svg |
| [ ] | Vegetable Biryani | `veg_biryani.webp` | Basmati rice cooked with vegetables and whole spices. | 4 | biryani.svg |
| [ ] | Mutton Biryani | `mutton_biryani.webp` | Tender mutton layered with spiced basmati rice. | 2 | biryani.svg |

### Dosa & South Indian (5)

| Done | Dish | File name | What to show | Menus | Current placeholder |
|---|---|---|---|---|---|
| [ ] | Idli (4) | `idli.webp` | Steamed rice cakes with sambar and chutney. | 3 | hoppers.svg |
| [ ] | Masala Dosa | `masala_dosa.webp` | Dosa filled with spiced potato. | 3 | hoppers.svg |
| [ ] | Plain Dosa | `plain_dosa.webp` | Thin fermented rice and lentil crepe with sambar and chutney. | 3 | hoppers.svg |
| [ ] | Ulundu Vadai (3) | `vadai.webp` | Crisp urad dhal fritters. | 3 | dessert.svg |
| [ ] | Poori with Potato Masala | `poori.webp` | Puffed fried bread with potato curry. | 2 | hoppers.svg |
