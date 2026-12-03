# Gridiron Champions — iOS app

Capacitor wrapper bundling the web game (www/ = test35 build: index.html + models/).

## To ship to TestFlight / App Store
1. Enroll in the Apple Developer Program ($99/yr). Organization (LLC) enrollment needs a D-U-N-S Number.
2. In App Store Connect, create the app record with bundle ID com.jtfresh90.gridironchampions.
3. Create an App Store Connect API key (Users and Access > Integrations) and add repo secrets:
   APP_STORE_CONNECT_API_KEY_ID, APP_STORE_CONNECT_API_ISSUER_ID, APP_STORE_CONNECT_API_KEY (base64 of the .p8).
4. Push this folder to GitHub; the iOS workflow builds on a Mac runner and uploads to TestFlight.

## Updating the game
Replace www/index.html and www/models/ with the new build, run `npx cap sync ios`, bump the version in Xcode project settings, push.
