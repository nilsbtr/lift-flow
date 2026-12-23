# Releases

`.github/workflows/release.yml` builds the app, signs it and publishes it.

| File                | For                                                                      |
| ------------------- | ------------------------------------------------------------------------ |
| `…-arm64-v8a.apk`   | Nearly all phones                                                        |
| `…-armeabi-v7a.apk` | Old phones with a 32-bit processor                                       |
| `….aab`             | The Play Store. An artifact of the workflow run, not part of the release |

All of them have the same version code and key, so one can be installed over the other.

## Publish a version

1. Raise `version` in `pubspec.yaml` in a pull request, for example to `0.2.0+1`. The number after the `+` only matters for local builds: a release uses the number of the workflow run, which always goes up.
2. After the merge, tag the commit on `main`:

   ```sh
   git switch main && git pull
   git tag v0.2.0 && git push origin v0.2.0
   ```

The workflow stops if the tag does not match `pubspec.yaml` or is not on `main`. A release tag can neither be moved nor deleted, so a mistake is fixed with the next version.

## Build an APK for testing

`gh workflow run release.yml` builds and signs `main` without publishing. The files are artifacts of that run:

```sh
gh run download <run id> --name apk          # or app-bundle
```

They have the same key as a release, so they install over one and keep the data.

## The signing key

Android only installs an update that is signed with the same key. If the key is lost, everybody has to uninstall the app and loses their data, so keep a copy of the file and its password somewhere safe.

It is set up once. `keytool` comes with Java and asks for a password:

```sh
keytool -genkeypair -keystore ~/lift-flow-release.keystore -storetype PKCS12 \
  -keyalg RSA -keysize 4096 -validity 10000 -alias liftflow -dname "CN=Lift Flow"

base64 < ~/lift-flow-release.keystore | gh secret set ANDROID_KEYSTORE_BASE64 --env release
gh secret set ANDROID_KEYSTORE_PASSWORD --env release
```

The secrets are in the environment `release`, which only `main` and tags such as `v0.2.0` can use. Only `.github/scripts/sign.sh` sees them, after everything is built.

## The Play Store

Google signs what the Play Store delivers. When the app is set up there, give Google a copy of this key instead of using a generated one, before the first open testing or production release. Otherwise the two versions have different signatures, and switching between them means losing the data.
