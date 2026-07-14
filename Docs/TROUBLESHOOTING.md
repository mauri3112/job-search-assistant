# Troubleshooting

## `xcodebuild` reports CommandLineTools

Install full Xcode, complete its first launch, then select it:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -license accept
xcodebuild -runFirstLaunch
```

## API key test fails

Confirm that the value is an OpenAI API key, not a ChatGPT login or subscription. Authentication, quota, rate-limit, unsupported-model, and malformed-request errors are displayed separately. Removing the key from Settings deletes the Keychain item.

## Output folder is inaccessible

Choose the folder again in Settings to replace the stale security-scoped bookmark. The app never silently changes the output destination.

## Scheduled search did not run

True closed-app scheduling requires a correctly signed helper, user approval under Login Items, shared App Group/Keychain entitlements, and an active user login session. Unsigned builds run at most one overdue catch-up search when the main app launches.

