# Royce – setup (about 10 minutes)

## 1. Create the database
Supabase dashboard → **SQL Editor** → New query → paste all of `schema.sql` → **Run**.
(It drops and recreates the Royce tables, so run it on a fresh project.)

**Already ran an earlier schema.sql?** Don't re-run it (it wipes data). Run only `update_accept_task.sql` instead.

## How tasks work
Customer posts a task. The first tasker to tap **Accept Task** gets it straight away (no proposal). They can then message the customer and post milestones (picked up, on the way, arriving) and updates with photos, then mark it complete. The customer confirms and can leave a review. A tasker can hold as many active tasks as they like and switch between them.

## 2. Auth settings
Supabase → **Authentication → URL Configuration**:
- **Site URL**: your deployed address (e.g. https://royce.netlify.app)
- **Redirect URLs**: add the same address.
For testing you can turn off **Authentication → Providers → Email → Confirm email**.
Google/Apple sign-in only work after you enable them under Providers.
Accounts that sign in with Google/Apple start as customers.

## 3. Deploy
Drag this whole folder (index.html, config.js, js/, img/) onto https://app.netlify.com/drop (or push to Vercel).
`config.js` already holds your project URL and publishable key. Never put the secret/service_role key in it.

**Milestones update:** if you already ran an older schema.sql, run `update_milestones.sql` once.

If you see "permission denied for table ..." run `fix_permissions.sql` once.

## Admin panel, states and the 30-minute cancel window
**Database:** if your tables already exist, run `update_admin.sql` once in the SQL Editor (choose **Run without RLS**; it enables RLS itself). It is safe to run twice and keeps your data. A fresh install of `schema.sql` already includes it.

**Admin signup is open:** anyone who creates an account at `/admin` becomes an admin automatically (run `update_admin_signup.sql` once). Because admins can read every message and contact detail, close it as soon as your team has signed up by running: `update public.admin_settings set value = 'false' where key = 'open_signup';` After that, admins add people with an invite code from the **Admins** tab.

**Or make an admin by hand:**
1. Supabase → Authentication → Users → **Add user** (email + password, tick auto confirm). Use a different email from your normal account.
2. SQL Editor: `insert into public.admins(user_id) select id from auth.users where email = 'YOUR-ADMIN-EMAIL';`
3. Open `https://YOUR-SITE/admin` and sign in. It has its own login and session, is not linked from the main site, and is hidden from search engines. Anyone who is not in the `admins` table is signed straight back out, and the database only returns data to admins.

**The panel:** Overview, Users (search, ban/unban, add strike), Tasks (every task, milestones with evidence photos, full history, messages, reviews; cancel, send back to list, mark completed, or mark the tasker as defaulted), Messages (all conversations), Reports and support, Audit log. Admins can read private messages and contact details for disputes, so mention this in your terms and privacy pages.

**Cancel window:** a tasker can release a task within 30 minutes of accepting it, if they have not posted progress yet. It goes back to the list and the same tasker cannot take it again. After 30 minutes there is no cancel button. If a tasker does not deliver, use **Tasker defaulted** in the admin panel: that gives a strike and reopens the task. 3 strikes bans the account automatically, and banned users cannot log in, accept tasks or post.

**States:** taskers choose a state and city at signup (editable in Profile Settings). Their task list starts on their state, and they can switch to their city, any other state, or Nationwide, and use quick filters (high budget, due in 24 hours, urgent, posted today, has milestones). Customers choose a state and city when posting. Tasks posted before this update have no state, so they only appear under Nationwide.

## Identity verification (mock KYC), the 20% fee and defaults
Run `update_kyc.sql` once after `update_admin.sql` (Run without RLS). A fresh `schema.sql` already includes it.

- **Who:** every customer and tasker can submit an ID in **Settings > Verification**: NIN, driver's licence, international passport or voter's card, plus a photo of the ID and a selfie holding it. This is a mock check: the database validates the format (for example a NIN must be 11 digits, the person must be 18 or older) and a Royce admin reviews the photos.
- **Admin:** **Verification** tab lists submissions, shows the full ID number, date of birth and both photos, and approves or rejects (a reason is required to reject). Approving also marks the profile as verified. Opening documents is written to the audit log. The same tab has two switches: taskers must be verified to accept tasks (default ON, enforced in the database) and customers must be verified to post tasks (default OFF).
- **Privacy:** photos are in a private storage bucket. Only the owner and admins can read them, through short-lived links. People can never change their own verification status. For real production use, connect a licensed identity provider (for example Smile ID, Dojah or Prembly) instead of manual review, and encrypt ID numbers.
- **20% fee:** tasker screens show the budget, the 20% Royce fee and what the tasker earns. Completed-task earnings are shown after the fee. It is also stated in the FAQ, terms and tasker signup.
- **Defaults:** warnings that a default (tasker cancels after 30 minutes or does not deliver; customer abandons a task or refuses to confirm finished work) can lead to loss of funds, strikes and suspension are shown on the accept panel, cancel box, post-task form, FAQ and terms. Real payments are not built yet, so no money moves automatically: today this is policy text plus strikes and bans.
- **Admin signup switch:** the **Admins** tab can now open or close admin signup without SQL.

## Editing the dashboard hero picture (adverts, seasonal greetings)
Run `update_site_content.sql` once after `update_admin.sql` (Run without RLS). Then in `/admin` open the **Site** tab: upload a new picture for the customer dashboard and another for the tasker dashboard, optionally add an `https://` link so the picture opens an advert page, and press Save. **Reset to default** brings back the Royce picture. Best size is about 900 x 600 px, landscape, with the important part on the right (the left edge fades into the card). Uploaded pictures also show in dark mode and as a banner on phones. The welcome text itself is unchanged.

## 4. Verify a tasker
Taskers start unverified. In Supabase → Table Editor → `profiles`, set `verified` to true.

## Not included yet
Paystack payments, phone-code verification, 2FA, email-change.


## Marketplace (shop)

Run `update_shop.sql` once after `update_site_content.sql` (Run without RLS). Full run order for an existing project: `update_admin.sql`, `update_admin_signup.sql`, `update_kyc.sql`, `update_site_content.sql`, `update_shop.sql`. Fresh installs only need `schema.sql`, which now includes everything.

- Sellers must be identity-verified (switch in `/admin` > Marketplace). Each listing has two options: **Escrow** (buyer pays before delivery, listing shows an **Escrow enabled** badge) and **Pay on delivery**. At least one is required, and buyers can only pick options every item in the order allows.
- Escrow orders carry the Royce fee (default 10%, change it in `/admin` > Marketplace). Pay on delivery orders carry no fee.
- **Escrow payment is in test mode.** The "Pay (test)" button calls `pay_order`, which just marks the order as held. To take real money, replace it with a Paystack or Flutterwave checkout plus a server-side webhook (needs a registered business and a secret key kept on a server, never in this site) that sets the order to paid. Release and refund already work through `order_action` and `admin_order_action`.
- Not in version 1: bank payouts to sellers, automatic release after a number of days, Royce taskers delivering orders, unpaid order auto-expiry.
- Admin: `/admin` > Marketplace lists orders (disputes first), listings (remove with a reason or restore), and lets you release, refund or cancel an order with a note.

### Pick-up or Royce delivery (chosen at checkout)

Run `update_delivery.sql` once after `update_shop.sql` (Run without RLS). At checkout the buyer chooses how to get the item:

- **I will pick it up or arrange it with the seller:** free. The order page has a Message seller button (and the seller gets Message buyer) to agree where and when.
- **Deliver it to me with a Royce tasker:** adds the delivery price (default 3,000 naira, change it in `/admin` > Marketplace) to the order total. Royce delivery is always paid through Royce, even when the seller only offers pay on delivery (the seller is not there to collect cash), so the Royce product fee applies. When the delivery task is confirmed complete, the seller's money is released automatically. The moment the payment lands, a pick-up and delivery task is posted to the task page (Deliveries, two photo milestones, areas only in the public text). The first tasker to accept gets it and chats with the buyer in the task chat. Cancelling the order cancels the task while it is still open; once a tasker has accepted, only an admin can cancel.

The delivery price is part of the order total and is not part of the seller's earnings or the Royce product fee. Paying the tasker out follows the same mock task payment as every other task for now. Only customer accounts can order Royce delivery. The seller's own "delivery fee" field was removed from listings.
