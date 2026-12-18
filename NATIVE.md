# Postmark on the App Store and Google Play

The app is wrapped with [Capacitor](https://capacitorjs.com), which runs the same web app inside a native iPhone and Android app. Everything native lives in the `native/` folder; the website on Vercel is unchanged.

## What the app already does when it runs natively
- **Location:** “Stamp here” uses the phone’s own location service (Capacitor Geolocation) instead of the browser’s.
- **Haptics:** a firm tap when Pip’s stamp lands.
- **Account deletion:** Passport → Account → “Delete my account” (Apple requires this). Run `supabase/account.sql` once in the Supabase SQL Editor first.
- **Sign in with Google:** Google blocks its sign-in page inside apps, so the app opens Google in the phone's own browser (Capacitor Browser) and comes back through the link `postmarkapp://auth-callback`. `npm run sync` adds that link to Android and iPhone for you (`scripts/deep-links.mjs`), and it is already on Supabase's list of allowed redirect URLs (Authentication → URL Configuration). If you ever change it, change all three.
- **Android back button:** closes the open card, sheet or photo first, then steps back through the map, and only then leaves the app (Capacitor App plugin).
- **Community safety:** friend rules to accept before adding friends, Report and Block on every friend and their photos, and a blocked list in Passport → Me. Run `supabase/moderation.sql` once (after `together.sql` and `photos.sql`). Reports appear in Supabase → Table Editor → `reports`.
- **Privacy policy:** `privacy.html`, linked from the Account section. Replace the placeholder contact email before submitting.

## One-time setup (on a Mac for iPhone; any computer for Android)
1. Install [Node.js](https://nodejs.org) (LTS), Xcode (Mac App Store) and/or Android Studio.
2. In a terminal:
   ```
   cd native
   npm install
   npm run build:web
   npx cap add ios
   npx cap add android
   npm run sync
   ```
   The last line copies the app in and sets up the Google sign-in return link.
3. The app ID is `com.ripplekour.postmark` (in `native/capacitor.config.json`). It is permanent once uploaded to Google Play, and must match the bundle ID you create in App Store Connect.

## Permissions text (needed or Apple will reject the build)
In Xcode, open `ios/App/App/Info.plist` and add:
| Key | Text |
|---|---|
| `NSLocationWhenInUseUsageDescription` | Postmark checks your location when you tap “Stamp here”, to confirm you’re really in that city. |
| `NSPhotoLibraryUsageDescription` | Choose travel photos to add to your passport. Postmark reads where each was taken to file it under the right city. |
| `NSCameraUsageDescription` | Take a photo to add to your passport. |

For Android, `npm run sync` adds the two location permissions (`ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION`) to `AndroidManifest.xml` for you, through `scripts/deep-links.mjs`.

## Every time you update the app
```
cd native
npm run ios       # copies the latest web app, syncs, opens Xcode
npm run android   # same for Android Studio
```
In Xcode: choose your team under Signing & Capabilities, pick “Any iOS Device”, then Product → Archive → Distribute App → App Store Connect. Test it with TestFlight before submitting for review.

## Store listing checklist
- App icon 1024×1024 (from `icon-512.png`’s artwork; no transparency for iOS)
- Screenshots: 1290×2796 (iPhone 6.9"/6.7") and 1284×2778 (6.5"); Google Play 1080×1920
- App preview video: 15–30 seconds, 886×1920 portrait
- Privacy policy URL: `https://postmark-lyart.vercel.app/privacy.html`
- Terms of use: `https://postmark-lyart.vercel.app/terms.html`
- Privacy labels: Email (account), Precise location (app functionality, not linked to tracking), Photos (app functionality), User content (postcards)
- Age rating questionnaire, description, keywords and support URL

## Version 4 (1.0.3): system bars

- `capacitor.config.json` sets `SystemBars` to `insetsHandling: "css"` and `style: "LIGHT"` (dark status-bar and navigation-bar icons on Postmark's light screens).
- The web app reads the real bar sizes (`--safe-area-inset-*`, falling back to `env(safe-area-inset-*)`) and keeps the tab bar and bottom buttons clear of Android's 3-button or gesture bar.
- Capacitor core, Android, iOS and CLI are now `^8.6.0` for the newer edge-to-edge fixes: run `npm install` in `native` before `npm run android`.
