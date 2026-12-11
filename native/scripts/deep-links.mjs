// Lets the phone hand postmarkapp://auth-callback links back to Postmark, so "Sign in with Google"
// can finish in the phone's own browser and return to the app. Safe to run again: it only adds what is missing.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';

const SCHEME = 'postmarkapp';
const HOST = 'auth-callback';

const manifest = 'android/app/src/main/AndroidManifest.xml';
if (existsSync(manifest)) {
  let xml = readFileSync(manifest, 'utf8');
  if (!xml.includes(`android:scheme="${SCHEME}"`)) {
    const filter = `
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="${SCHEME}" android:host="${HOST}" />
            </intent-filter>
`;
    const launcher = xml.indexOf('android.intent.category.LAUNCHER');
    const end = launcher >= 0 ? xml.indexOf('</intent-filter>', launcher) : -1;
    if (end < 0) { console.error('deep-links: could not find the main activity in AndroidManifest.xml; add the intent filter by hand (see NATIVE.md).'); process.exit(1); }
    const at = end + '</intent-filter>'.length;
    xml = xml.slice(0, at) + filter + xml.slice(at);
    writeFileSync(manifest, xml);
    console.log('deep-links: Android will now open postmarkapp:// links in Postmark.');
  } else console.log('deep-links: Android link already set up.');
}

const plist = 'ios/App/App/Info.plist';
if (existsSync(plist)) {
  let x = readFileSync(plist, 'utf8');
  if (!x.includes(`<string>${SCHEME}</string>`)) {
    const entry = `\t<key>CFBundleURLTypes</key>\n\t<array>\n\t\t<dict>\n\t\t\t<key>CFBundleURLName</key>\n\t\t\t<string>postmark-auth</string>\n\t\t\t<key>CFBundleURLSchemes</key>\n\t\t\t<array>\n\t\t\t\t<string>${SCHEME}</string>\n\t\t\t</array>\n\t\t</dict>\n\t</array>\n`;
    if (x.includes('<key>CFBundleURLTypes</key>')) { console.error('deep-links: Info.plist already has URL types; add the postmarkapp scheme by hand (see NATIVE.md).'); }
    else { x = x.replace(/<dict>\n/, m => m + entry); writeFileSync(plist, x); console.log('deep-links: iPhone will now open postmarkapp:// links in Postmark.'); }
  } else console.log('deep-links: iPhone link already set up.');
}
