# Release on Google Play

`tools/build_apk.sh` makes an APK for testing, signed with the demo key. A shop needs the following as well.

## Once

1. **Settle the name and the id.** Check that nobody else owns "SHIFTLINE" for games. The id `com.shiftline.racing`
   can never change after the first upload; it is in `flutter_app/android/app/build.gradle.kts` and
   `supabase/functions/race-invite/invite.ts`.
2. **Make the upload key**, and keep a copy somewhere safe outside this computer:

   ```bash
   keytool -genkeypair -v -keystore flutter_app/android/upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000
   ```

   Then write `flutter_app/android/key.properties`. Git ignores both files.

   ```
   storeFile=upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

3. **Fill in `SUPPORT_EMAIL`** in `.env`. The app shows it under Privacy.
4. **Have the privacy policy checked**, then put it on a public web page:
   `flutter_app/assets/legal/privacy.txt`. Play also asks for a web page where players can request deletion of
   their account without the app.
5. **Fill in the Play forms**: data safety (email address, user name, game progress; nothing shared or sold),
   content rating, target age, screenshots.

## Each release

1. Raise `version` in `flutter_app/pubspec.yaml`; the number after `+` must grow.
2. Run the tests in the [README](../README.md).
3. `tools/deploy_server.sh` before the app goes out: old apps keep working with a newer server, not the reverse.
4. `BUNDLE=1 tools/build_apk.sh` makes `shiftline.aab`.
5. Try it from Play's internal test track on a slow and a fast phone. Watch the frame rate in the pause menu, the
   heat and the battery over ten races, and one race between friends on two networks.
