# Setting up Google backup

Google only lets apps in that it knows. This has to be done once, by whoever
builds Roomtone. Without it the app works as before and shows nothing of the
backup.

Google renames these pages from time to time; what counts is in bold.

## 1. A project

1. Open <https://console.cloud.google.com/> and create a project, "Roomtone".
   **Both clients below have to be in this one project**: the hidden folder
   belongs to it, and a backup from a phone can only be found on a computer if
   both use the same one.
2. APIs & Services, Library: enable the **Google Drive API**.

## 2. The consent page

Google Auth Platform (formerly "OAuth consent screen"):

1. Audience: **External**.
2. Data access: add the scope **`https://www.googleapis.com/auth/drive.appdata`**
   and no other. Google counts it as not sensitive, so the app needs no full
   verification. Showing a name and logo of its own takes a lighter one.
3. Publish the app: **"In production"**. While it is in "Testing", only the
   testers you list get in, and desktops are signed out after 7 days.

## 3. The Android client

Clients, Create client, **Android**:

- Package name: `tech.voska.rtsp_mixer`
- SHA-1 of the key the release is signed with:

  ```sh
  keytool -list -v -keystore upload-keystore.jks -alias <alias> | grep SHA1
  # or from an APK that was released
  apksigner verify --print-certs rtsp-mixer-*-android.apk | grep SHA-1
  ```

There is nothing to copy into the app: Google knows it by these two. A build
signed with another key (a debug build, or a branch build without the secrets)
is refused until it has an Android client of its own with its own SHA-1.

## 4. The desktop client

Clients, Create client, **Desktop app**. It gives a client ID and a client
secret. No redirect address has to be entered: the app opens a port on
`127.0.0.1` for as long as somebody signs in.

The secret is built into the app, where anybody can find it. Google knows that
and does not rely on it for desktop apps; PKCE protects the sign-in.

## 5. Tell the builds

In the GitHub repository, Settings, Secrets and variables, Actions:

| Kind | Name | Value |
|---|---|---|
| Variable | `GOOGLE_CLIENT_ID` | client ID of the desktop client |
| Secret | `GOOGLE_CLIENT_SECRET` | client secret of the desktop client |

`GOOGLE_CLIENT_ID` also switches the backup on in the Android build. On your own
computer:

```sh
flutter run --dart-define=GOOGLE_CLIENT_ID=... --dart-define=GOOGLE_CLIENT_SECRET=...
```

## 6. Try it

1. On a phone: Settings, Google backup, connect, choose a password, "Back up now".
2. On a computer, with the same account: Settings, Google backup, connect,
   "Restore or delete a backup". The phone has to be in the list. **If it is
   not, the clients are in different projects.**

When it says that it did not work, Logs has a line with `[BACKUP]`:

| In the log | Means |
|---|---|
| `accessNotConfigured` | the Drive API is not enabled (step 1) |
| `failed` with `10:` or `DEVELOPER_ERROR` | package name or SHA-1 do not match (step 3) |
| `invalid_client` | client ID or secret is wrong (step 5) |

## Withdrawing the permission

"Disconnect" in the app only forgets the account on that device. The permission
itself can be withdrawn in the Google account, under apps with access. That
applies to every device, and Google may delete the backups with it.
