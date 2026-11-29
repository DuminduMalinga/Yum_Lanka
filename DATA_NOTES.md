# Restaurant data notes

`assets/data/restaurants.json` holds one restaurant for each of Sri Lanka's 25 districts. It is **sample data** for a learning project.

## What is sourced and what is invented

| Field | Where it comes from |
|---|---|
| Name, area, street address, phone | Web search result summaries (travel guides and listing sites). The pages weren't opened one by one. Fields are left empty where the results gave nothing. |
| `sourceUrl` | A page from the search results for that restaurant. Check it before relying on the entry. |
| Latitude and longitude | Approximate town-level points, not the exact building. |
| Menu, descriptions and prices | **Invented.** Generic dishes for the cuisine, not the restaurant's real menu. |
| Ratings, review counts, fees, delivery times, minimum order | **Invented.** |

The restaurant picks are not a verified "best in district" ranking. Opening status wasn't checked.

## Confidence

`confidence` describes how well the search results supported the name and location.

- **High:** Colombo, Kandy, Galle, Anuradhapura.
- **Medium:** Kalutara, Matale, Nuwara Eliya, Matara, Hambantota, Jaffna, Vavuniya, Ampara, Trincomalee, Kurunegala, Polonnaruwa, Badulla.
- **Low (replace with a place you know):** Gampaha, Kilinochchi, Mannar, Mullaitivu, Batticaloa, Puttalam, Monaragala, Ratnapura, Kegalle.

Some picks are in a district but outside its main town: Arugam Bay (Ampara), Ella (Badulla) and Tangalle (Hambantota).

## Format

- Prices are whole Sri Lankan rupees.
- `categories` are the app's category IDs (`kottu`, `hoppers`, `biryani`, `burgers`, `pizza`, `desserts`, `drinks`).
- `cuisines` are display labels used by the filters.
- After editing the JSON, run `npm run seed:build` in `backend/` to regenerate `db/seed.sql`.
