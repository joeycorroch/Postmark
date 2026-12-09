# Setting up Postmark's database (Supabase) — step by step

You only need to do this once. It takes about 5 minutes and you don't need to know any code.
Everything is in **one file**: `supabase/setup-all.sql`. It's safe to run again later; it won't break anything that's already set up.

## 1. Open your project
1. Go to <https://supabase.com/dashboard> and sign in.
2. Click your **Postmark** project.

## 2. Open the SQL Editor
1. In the left sidebar, click the icon that looks like a little terminal/document labelled **SQL Editor**.
2. Click **+ New query** (top left of the editor).

## 3. Paste the setup file
1. Open `supabase/setup-all.sql` on GitHub: <https://github.com/joeycorroch/postmark/blob/main/supabase/setup-all.sql>
2. Click the **Copy raw file** button (two overlapping squares, top right of the file).
3. Click inside the big empty box in the SQL Editor and paste (Ctrl+V / Cmd+V).

## 4. Run it
1. Click the green **Run** button (bottom right), or press Ctrl+Enter / Cmd+Enter.
2. If Supabase shows a box saying the query has *destructive operations* (it does this because the file removes old rules before re-adding them), click **Run this query**.
3. You should see **"Success. No rows returned."** That's it.

## 5. Check it worked (optional)
1. Click **Table Editor** in the sidebar. You should see these tables:
   `passports`, `profiles`, `postcards`, `friend_links`, `friends`, `shared_trips`, `trip_members`, `trip_photos`, `blocks`, `reports`.
2. Click **Storage** in the sidebar. You should see a bucket called **photos** (private).

## Where to find reports
When someone taps **Report**, it appears in **Table Editor → reports**. The `reported` column is the account that was reported; look them up under **Authentication → Users**. To remove someone, delete their user there (this also deletes everything they've saved).

## If something goes wrong
Copy the red error message and send it to Claude. Nothing is half-applied in a way that loses data: you can fix the problem and run the whole file again.

## Keep the free project awake
Free Supabase projects pause after a week with no activity. If testers say the app can't sync, open the dashboard and click **Restore project**.

## Turn on "Sign in with Google"

Already done for you: the Site URL is `https://postmark-lyart.vercel.app` and the redirect list allows `https://postmark-lyart.vercel.app/**`.

You do the rest, because it creates a secret that only you should copy (about 10 minutes):

1. Go to <https://console.cloud.google.com>. In the project picker at the top, choose **New project**, name it **Postmark** and create it. Make sure it's selected.
2. Open **Google Auth Platform** (search for it at the top) and tap **Get started**:
   - App name: **Postmark** · User support email: **ripplekour@gmail.com**
   - Audience: **External** · Contact email: **ripplekour@gmail.com** · agree, then **Create**.
3. **Branding**: add the app logo (`icon-512.png`), home page `https://postmark-lyart.vercel.app`, privacy policy `https://postmark-lyart.vercel.app/privacy.html`, terms `https://postmark-lyart.vercel.app/terms.html`. Save.
4. **Audience**: tap **Publish app** so anyone can sign in, not just test users. Postmark only asks for name and email, so Google doesn't need to review it.
5. **Clients** → **Create client**:
   - Application type: **Web application** · Name: **Postmark web**
   - Authorised JavaScript origins: `https://postmark-lyart.vercel.app`
   - Authorised redirect URIs: `https://xnpdpzweodopmtphivxd.supabase.co/auth/v1/callback`
   - **Create**. Keep the window open: it shows the **Client ID** and **Client secret** (download the JSON too; the secret is only shown once).
6. In Supabase: **Authentication → Sign In / Providers → Google**. Turn it on, paste the Client ID and Client secret, then **Save**.
7. Tell Claude "Google is on". It will switch `googleSignIn` to `true` in `config.js`, and the Google button in the app starts working.

Never share the Client secret with anyone, including Claude.
