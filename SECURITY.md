# Security policy

## Reporting a vulnerability

Please **don't open a public issue** for a security problem. Report it privately through GitHub:
open the repository's **Security** tab and choose **Report a vulnerability**. Include what is
affected, how to reproduce it, and what an attacker could do with it.

We aim to answer within a week. Once a fix is released, we'll credit you in the advisory unless
you prefer otherwise.

Problems in the server, in what it allows a user to do, or in Keycloak's configuration belong to the
[backend repository](https://github.com/tornotron/echno-backend), reported the same private way.

## Supported versions

The app is in early development and has no releases yet. Fixes go into `development`.

## What the app does to protect users

* **Signs in with Keycloak's authorization code flow and PKCE**, in the system's web authentication
  sheet, so the app never sees the password someone signs in with. Creating an account is the one
  place where it handles a password: it sends the new one to the backend, and doesn't store or log
  it. As a public client, the app holds no client secret.
* **Keeps tokens in the Keychain only**, readable after the device's first unlock so a session can
  refresh in the background, and bound to this device: they are left out of backups and device
  transfers. No token or password goes in `UserDefaults` or a file.
* **Refreshes one token at a time.** Keycloak rotates refresh tokens, so a second refresh running
  at once would present a spent token; the app serializes them.
* **Uses HTTPS only.** Plain HTTP is refused at launch for every host except this machine, which a
  developer may use for a local backend in Debug builds.
* **Sends tokens only where they belong.** The few calls made before signing in are exempted by
  operation name, not by path, so a path changed on the server can't start sending a token to an
  anonymous endpoint.
* **Treats the organization header as a tenant boundary.** `X-Organization-Id` comes from the
  user's own memberships, never from text they type.
* **Logs no secrets.** Tokens, passwords and request bodies are never logged, not even in part.
  Details that can name people, from a server error or from an answer the app couldn't read, are
  marked private in the system log, so they are redacted in logs collected from someone else's
  device.
* **Trusts nothing from the network.** Responses are decoded into typed models, and a field that
  must be present fails loudly instead of being defaulted.
* **Keeps secrets out of the repository.** Endpoints come from build settings, none of which is a
  secret; test credentials live in git-ignored files.

The app only shapes what the user sees. Whether a user may read or change something is always
decided by the server.
