# Contributing to Memory Watch

Bug reports, ideas and pull requests are welcome, in English or Portuguese.
Please be kind and assume good faith.

## Reporting a bug or suggesting something

[Open an issue](https://github.com/leandrooricchio/omarchy-memory-watch/issues/new/choose) and pick a form. Look through the
[existing issues](https://github.com/leandrooricchio/omarchy-memory-watch/issues?q=is%3Aissue) first.

Do not report a security problem in an issue. Follow the
[security policy](.github/SECURITY.md) instead.

## Setting up

You need [Omarchy](https://omarchy.org/) and, for the fork command below,
the GitHub CLI.

Link your clone as the installed plugin, then enable it:

```bash
gh repo fork leandrooricchio/omarchy-memory-watch --clone
cd omarchy-memory-watch
ln -s "$PWD" ~/.config/omarchy/plugins/io.github.leandrooricchio.memory-watch
omarchy-shell shell rescanPlugins
omarchy plugin enable io.github.leandrooricchio.memory-watch right
```

If the plugin is already installed, remove it first with
`omarchy plugin remove io.github.leandrooricchio.memory-watch`.

If an edit does not show up, run `omarchy restart shell`. QML errors land in
the journal:

```bash
journalctl --user --since -5min | grep -i io.github.leandrooricchio.memory-watch
```

## Sending a pull request

Nobody commits to `main` directly, the maintainer included: every change goes
through a pull request, and its checks have to pass.

1. For anything bigger than a small fix, open an issue first, so you don't
   spend time on something that won't fit.
2. Create a branch from `main` and keep to one subject per pull request.
3. Run the checks:

   ```bash
   node tests/model.test.js
   python3 -m unittest discover -s tests
   omarchy plugin validate .
   ```

4. Open the pull request against `main` and fill in the template. For a
   visible change, add a screenshot.

Leave the `version` in `manifest.json` alone; the maintainer sets it
when releasing.

### Rules for the code

- Every user-visible string goes through `strings.t("key", "English")`, with
  the key in both `i18n/en.json` and `i18n/pt-BR.json`.
- Formatting and other pure logic belong in `Model.js`, with a test. Reading
  processes belongs in `bin/memory-watch-ctl`.
- Keep it cheap: the closed popup must not poll faster, and the bar figure
  must not start a process. See the resource budget in the README.
- Terminate never touches the desktop session, and signals only the process
  the user confirmed.
- Text from outside the plugin, such as a process or device name, uses
  `textFormat: Text.PlainText`.
- Colors come from `Commons.Color` and animation lengths from
  `Style.duration()`, so the plugin follows the user's theme.

## For the maintainer: merging and the plugin store

The [Omarchy plugin store](https://plugins.omarchy.org) verifies one exact
commit. Any newer commit on `main`, even one that only changes a document,
makes the listing show **Update unverified** at the store's next refresh,
until that commit is verified too. So:

1. Let documentation and other small pull requests wait for the next release.
2. After merging, run `git rev-parse origin/main` on a fresh fetch.
3. Open the store's
   [Plugin verification form](https://github.com/omacom/omarchy-plugin-marketplace/issues/new?template=verify-plugin.yml)
   right away, with **Verify and publish a newer upstream commit**, the plugin
   id `io.github.leandrooricchio.memory-watch` and that full commit.
4. Merge nothing else until the store has published it.

## License

Contributions are released under the [MIT license](LICENSE) of this project.
