# Mac App Store

App Store Connect record, bundle ID `com.iokig.undernotch` and profile were made on 27 December 2026. The listing
text (`store/listing.json`), screenshots (`tools/store-shots.swift`), age answers and price (free) are uploaded by
`tools/asc_setup.py`. Nothing in this repo submits for review.

Each release:

```sh
export ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_KEY_PATH=~/.appstoreconnect/private_keys/AuthKey_….p8
UPLOAD=1 tools/release.sh store     # build, sign, upload
tools/asc_setup.py ready            # once Apple has processed it: attach the build, contact, notes, countries
```

The first signing shows a macOS password box for each store certificate. Choose Always Allow.
Then submit in App Store Connect. The version is set to be released by hand after approval.

## Review risks

- Posting mouse events to another app from the sandbox is allowed with the Accessibility permission, but reviewers
  look closely at it. The notes say plainly what it is for.
- The event carries field 0x33 (target window), which Apple does not document. Without it hidden items do not
  open (tested on 26.6.2).
- If review refuses, the direct edition (`tools/release.sh direct`) has no such limit and also knows app names.
