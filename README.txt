UNISHOPING BUYER WEBSITE — FULL PAGE STRUCTURE
ONLY the Buyer/Customer website. Seller and Admin are separate projects.

Six separate HTML pages:
1. index.html — Login / Register
2. home.html — Home shop, featured businesses, search, tags, product grid and business profile
3. orders.html — My Order Updates
4. account.html — My Account and customer profile details
5. cart.html — Cart / Checkout on the same page
6. notifications.html — In-app Notifications

Each HTML file contains its own CSS and JavaScript. manifest.json, service-worker.js,
assets and supabase-setup.sql are supporting files.

Setup:
1. Run supabase-setup.sql in Supabase Dashboard > SQL Editor.
2. Add sample businesses and products; set is_active=true and link product.business_id to a business.
3. Set Supabase Auth email confirmation and allowed redirect URLs for your HTTPS hosting URL.
4. Deploy the extracted files to HTTPS hosting.

Important:
- Product browsing, search, tags, cart, quantity changes, login/register, profile save,
  order list and notifications are connected to the starter Supabase schema.
- Cart is stored on the device until secure checkout is built.
- Order creation is server-only; the browser cannot create fake paid orders.
- Online card payment is NOT live. The checkout button will not take money or collect card data.
  A guardian-managed payment account, provider confirmation of multi-seller settlement,
  server-side payment verification, refunds and seller payout logic are required first.
- Near Me is a placeholder until location support and customer consent are implemented.
- Never put a service_role or secret key in browser code.
