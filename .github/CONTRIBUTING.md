# Contributing

**Pull requests from outside are closed.** GitHub only lets collaborators open them.

What helps a lot:

- [Report a bug](https://github.com/nilsbtr/lift-flow/issues/new?template=bug.yml)
- [Suggest an idea](https://github.com/nilsbtr/lift-flow/issues/new?template=idea.yml)

Please report security problems [in private](SECURITY.md).

The rest of this page is for collaborators.

## Set up

Needs [Flutter](https://docs.flutter.dev/get-started/install) and the Android SDK. CI uses the Flutter version in [`.github/actions/flutter/action.yml`](actions/flutter/action.yml).

```sh
flutter pub get
flutter run
```

[AGENTS.md](../AGENTS.md) describes the architecture, the conventions and the traps, for people and coding agents alike.

## Before a pull request

```sh
flutter analyze && flutter test && flutter build bundle
```

- One topic per pull request. For anything larger, open an issue first.
- The title says what changes, as an instruction: "Add a filter for archived exercises". It becomes the commit on `main`, because pull requests are squashed.
- Commits are signed. `main` does not accept unsigned ones.
- New behavior comes with a test. [AGENTS.md](../AGENTS.md#tests) says which file it belongs in.
- After a change to `lib/data/database.dart`, run `dart run build_runner build` and commit the result. A change to the schema also needs a migration and has to keep old backups importable.
- Screens work in both themes, with large text and on a tablet.

## License

Contributions are published under the [MIT license](../LICENSE) of the project.
