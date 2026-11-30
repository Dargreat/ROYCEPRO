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

## 4. Verify a tasker
Taskers start unverified. In Supabase → Table Editor → `profiles`, set `verified` to true.

## Not included yet
Paystack payments, phone-code verification, 2FA, email-change.
