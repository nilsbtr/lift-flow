# Releases

`.github/workflows/release.yml` builds the app, signs it and publishes it.

| File                | For                                                                      |
| ------------------- | ------------------------------------------------------------------------ |
| `…-arm64-v8a.apk`   | Nearly all phones                                                        |
| `…-armeabi-v7a.apk` | Old phones with a 32-bit processor                                       |
| `….aab`             | The Play Store. An artifact of the workflow run, not part of the release |

All of them have the same version code and key, so one can be installed over the other.

## Publish a version

1. **Merge** everything that belongs in the version. Merging alone never publishes anything.
2. **Try it** on a phone with a [test build](#get-a-test-build) if something changed that tests do not cover, such as notifications, the widget or a package.
3. **Start the release.** On GitHub, open **Actions › Release › Run workflow** and choose the kind, or use the command line:

   ```sh
   gh workflow run release.yml -f kind=minor
   ```

4. **Wait** about 15 minutes. The workflow chooses the version, waits until CI has passed on `main`, builds and signs the app, creates the tag and publishes the release with both APKs.
5. **Describe it.** The notes start as a list of the pull requests since the last release, made from their titles. Put a few sentences for users above it: what is new, and what they have to do, if anything. The pencil on the release page edits it, or:

   ```sh
   gh release view v1.1.0 --json body --jq .body > notes.md
   gh release edit v1.1.0 --notes-file notes.md
   ```

| Kind    | Version        | For                                             |
| ------- | -------------- | ----------------------------------------------- |
| `test`  | `1.0.0-test`   | Trying `main` on a phone. Not published         |
| `patch` | 1.0.0 to 1.0.1 | Only fixes                                      |
| `minor` | 1.0.0 to 1.1.0 | Something new                                   |
| `major` | 1.0.0 to 2.0.0 | A milestone, or when users have to do something |

The kind describes what changes for users, not in the code.

### If something goes wrong

- **The workflow fails before "publish":** nothing was published. Fix the cause and start it again. The version stays the same, only the build number goes up.
- **The release has a bug:** publish a `patch`. A release tag can neither be moved nor deleted, and phones do not install a lower build number over a higher one.

## Version numbers

The latest release is the only place that knows the current version. Nothing has to be raised in a file, and `pubspec.yaml` stays at `0.0.0`, which is what local builds show.

Settings shows the version and, in brackets, the build number. That is the number of the workflow run and the version code for Android. It goes up with every build, also for tests, so a newer build always installs over an older one. Do not rename or replace `release.yml`: the count would start again at 1.

## Get a test build

The files are artifacts of the run:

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

The secrets are in the environment `release`, which only `main` can use. Only `.github/scripts/sign.sh` sees them, after everything is built.

## The Play Store

Google signs what the Play Store delivers. When the app is set up there, give Google a copy of this key instead of using a generated one, before the first open testing or production release. Otherwise the two versions have different signatures, and switching between them means losing the data.
