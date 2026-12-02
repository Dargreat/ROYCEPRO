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

## 4. Verify a tasker
Taskers start unverified. In Supabase → Table Editor → `profiles`, set `verified` to true.

## Not included yet
Paystack payments, phone-code verification, 2FA, email-change.
