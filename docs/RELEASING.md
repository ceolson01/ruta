# Releasing Ruta

People install Ruta with the command in the README, which runs
[`site/install.sh`](../site/install.sh). It downloads `Ruta.zip` from the latest GitHub release, so
publishing a release is all it takes to ship an update. **Check for Updates…** in the app finds the
same release through GitHub's API.

1. Set `MARKETING_VERSION`, and raise `CURRENT_PROJECT_VERSION`, in `Config/Shared.xcconfig`. Commit.
2. Run `make test`, `make lint` and `make release`. The last one writes `.build/release/Ruta.zip`.
3. Tag the commit and publish it:

   ```sh
   git tag -s v0.2.0 -m "Ruta 0.2.0"
   git push origin main v0.2.0
   gh release create v0.2.0 .build/release/Ruta.zip --verify-tag --title "Ruta 0.2.0" --notes "What changed"
   ```

The asset must be called `Ruta.zip`: the installer, the website and the app look for it by name. The
tag must be the version, `v0.2.0`: the app compares it with its own, and refuses a download whose
version differs.

The website, <https://ceolson01.github.io/ruta/>, is `site/`. A push to `main` that changes it
deploys it (`.github/workflows/pages.yml`).

## The release certificate

`make release` signs with a self-signed certificate called "Ruta Release". It makes the certificate
the first time it runs, in its own keychain, `~/Library/Keychains/ruta-release.keychain-db`. The
keychain's password is in the login keychain, as "Ruta release keychain".

**Back up both.** The installer and the app's own updater accept only apps signed with this
certificate, and macOS ties each user's Accessibility permission to it. With a new one, `signer` in
`site/install.sh` has to change, installed copies can't update themselves, and everyone has to run
the install command and allow Ruta again. This prints the password to store with the keychain file:

```sh
security find-generic-password -s "Ruta release keychain" -w
```

## Why it isn't notarized

Notarization needs a Developer ID certificate, which comes with a paid Apple Developer Program
membership. Without it, macOS blocks a copy downloaded in a browser until the user clicks Open
Anyway. It checks only files marked as downloaded, and `curl` doesn't mark them, which is why the
Terminal command is the recommended way to install.

With a membership, sign with the Developer ID in `Scripts/release.sh`, notarize the zip with
`xcrun notarytool`, staple the app, and change the requirement `site/install.sh` checks. That is a
new certificate too, so everyone has to run the install command and allow Ruta once more.
