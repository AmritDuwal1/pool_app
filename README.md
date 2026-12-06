# cuerift

CueRift: Online 8-Ball. See the README in the repository root.

## Android release signing

Release builds are signed with the upload key named in `android/key.properties`
(git-ignored; template in `android/key.properties.example`). Without that file
they fall back to the debug key, which Google Play rejects. Create the key once
and keep a backup of the `.jks` file and its passwords:

```bash
cd android
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 \
  -validity 10000 -alias upload
cp key.properties.example key.properties   # then fill in the passwords
cd .. && flutter build appbundle --release  # build/app/outputs/bundle/release/app-release.aab
```

Enrol in Play App Signing when you upload, so a lost upload key can be reset.
Bump `version:` in `pubspec.yaml` (the `+N` build number) for every upload.

## Web

`flutter build web --release --base-href /play/` builds the browser version that
`deploy/deploy.sh` publishes at https://cuerift.amritduwal.com.np/play/.
