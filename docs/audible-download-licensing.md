# Audible download licensing: investigation and fixes

Recorded on 2026-11-02 after a user confirmed that downloading worked with the updated registration.

## Context

Loudible is the native macOS application in `NativeMac`. It is independent of Libation's C# application and implements its own Audible authentication, license requests, downloads, and exports.

The investigation began by tracing Libation's download flow without reading NativeMac, then comparing that trace with Loudible. Libation's dependency was pinned to `AudibleApi` 14.1.2. Inspection of the packaged assembly and its embedded debug information identified the matching source commit, `f6e8afef8a3f2385ba99c1379d44118947305e46`, so the comparison used version-matched source rather than an assumption about upstream HEAD.

The relevant flow is:

1. Load a registered device identity and maintain its tokens.
2. Send an ADP-signed POST to the book's marketplace at `/1.0/content/{ASIN}/licenserequest`.
3. Require a granted license and decrypt its ADRM voucher using the registered identity.
4. Fetch corrected chapter metadata for the same content reference.
5. Download the license's `content_metadata.content_url.offline_url` using Audible's player user agent.

Loudible already matched the license endpoint, marketplace selection, RSA PKCS#1 v1.5/SHA-256 signing, and normal voucher derivation. The investigation found separate differences in request construction, chapter handling, and device registration.

## Initial problems and fixes

### License request payload

The original payload omitted fields present in Libation's default request. [LicenseRequest](../Sources/LoudibleAdapters/LicenseResponse.swift) now sends:

```json
{
  "consumption_type": "Download",
  "supported_media_features": {
    "drm_types": ["Adrm", "Mpeg"],
    "codecs": ["mp4a.40.2"],
    "chapter_titles_type": "Tree",
    "previews": false,
    "catalog_samples": false
  },
  "spatial": false,
  "quality": "High",
  "tenant_id": "Audible",
  "response_groups": "last_position_heard,pdf_url,content_reference,chapter_info"
}
```

The serialized body is signed and sent unchanged. Including `Mpeg` matches Libation's request; this change did not add unencrypted MPEG or Widevine response handling to Loudible.

### Download user agent

The downloader previously used its default networking user agent. [AlamofireFileDownloader](../Sources/LoudibleAdapters/AlamofireFileDownloader.swift) now copies its supplied session configuration and sets:

```text
com.audible.playersdk.player/3.96.1 (Linux;Android 14) AndroidXMedia3/1.3.0
```

The configured user agent applies to fresh transfers, native resume attempts, and fallback transfers. The shared downloader also uses it for cover downloads. Other supplied headers are preserved, and the caller's configuration is not mutated. CDN transfers do not receive the license request's ADP credentials.

### Chapter correction

Loudible previously used chapters directly from the license response. Libation makes a separate metadata request because the license's chapter information can be inaccurate.

[AudibleHTTPAPI](../Sources/LoudibleAdapters/AudibleHTTPAPI.swift) now performs an unsigned GET to the book's marketplace after successfully parsing the license. [ContentMetadataResponse](../Sources/LoudibleAdapters/ContentMetadataResponse.swift) constructs and processes the request:

```text
/1.0/content/{ASIN}/metadata
  ?response_groups=chapter_info,content_reference
  &chapter_titles_type=Tree
  &acr={ACR}
  &drm_type=Adrm
  &file_version={fileVersion}
```

Chapters and runtime are replaced only when the returned content reference matches the license reference and the chapter data is valid. Equality covers ACR, ASIN, codec, content format, content size, file version, marketplace, SKU, tempo, and version. Numeric and numeric-string file versions are normalized.

This correction is deliberately best effort: missing reference data, mismatches, malformed metadata, HTTP failures, and transport failures preserve the original chapters and runtime. Cancellation still stops the job. Corrected chapters flow into both the saved download manifest and the export request. Existing saved manifests are not rewritten.

## Remaining failure: `CustomerThrottled`

After those changes, a live download attempt still returned a denied license. The response included these eligibility reasons; account and title identifiers are omitted here:

```text
Membership / RequesterEligibility: Customer is not part of any plans
Ownership / CustomerThrottled: Customer id [...] being throttled
Client / RequesterEligibility: ... does not has access to asin[...]
AYCL / ContentEligibility: Asin: [...] is not eligible for AYCL
```

The refusal occurred during license acquisition, before either the audio transfer or chapter correction. Loudible does not automatically retry this license denial. The response alone did not establish whether the account was subject to a genuine rate limit, had an entitlement problem, or was affected by its registered device profile.

An upstream investigation provided a specific lead. The maintainer of the Python `audible` package compared two fresh iPhone registrations using the same account, title, license payload, and ADP authentication. The older profile received `CustomerThrottled`; the newer profile received an ADRM license. Loudible used the exact older profile from that comparison. See [the upstream investigation and merged fix, PR #910](https://github.com/mkb79/Audible/pull/910).

## Device registration fix

[AudibleLoginFactory](../Sources/LoudibleAdapters/AudibleLoginFactory.swift) was updated to the upstream iPhone profile:

| Registration field | Previous value | Updated value |
| --- | --- | --- |
| Device serial | 32 uppercase UUID hex characters | 40 random ASCII alphanumeric characters, preserving case |
| App version | `3.56.2` | `4.60` |
| Registered iOS version | `15.0.0` | `26.2` |
| Software version | `35602678` | `46000856` |
| Browser user-agent OS token | `15_0` | `18_7` |

Serial generation uses the injected random-byte source, backed by `SystemRandom` in production. Rejection sampling excludes byte values 248–255 before mapping onto the 62 ASCII letters and digits, avoiding modulo bias. The same serial is carried through OAuth client-ID encoding, registration, and the saved device identity.

Shared profile constants keep the registration body, initial MAP cookie, API user agent, and token-refresh request consistent. The browser user agent uses upstream's observed `18_7` token rather than deriving `26_2` from the registered OS version: WebKit's web-view OS token is frozen independently of that registration value.

Existing credentials are preserved. Changing code or refreshing an access token does not replace the device registration already held by Audible.

## Activation and observed outcome

To activate the updated profile:

1. Build and launch the updated Loudible app.
2. Sign out, then sign in again to register a fresh device.
3. Attempt one book download.

Signing out does not deregister the old device on Amazon's side. No automatic credential deletion or registration migration was added.

After the updated app was built and relaunched, the user confirmed that downloading worked. This supports the registration-profile diagnosis for this incident. It does not isolate the serial format from the version-field changes, prove that every initial payload difference caused a failure, or establish a universal fix for `CustomerThrottled`. Genuine throttling and entitlement refusals remain possible; repeated attempts should not be used as a diagnostic loop. [Libation's upstream throttling guidance](https://github.com/rmcrackan/Libation/issues/2112) warns that retries can extend actual throttling periods.

## Validation and boundaries

- All 289 automated tests passed after the registration update.
- Formatting, SwiftLint, dead-code analysis, and app packaging checks passed.
- Tests cover the exact license payload and its transmitted-body signature, download user agents on loopback transfers, metadata matching and fallback, cancellation, and corrected chapters reaching manifests and exports.
- Registration tests cover serial format and rejection sampling, OAuth/registration identity consistency, profile values, login cookies and user agents, token refresh, and preservation of both old and new serial formats through session serialization.
- Automated tests use synthetic credentials and local servers; they do not contact Audible or the real Keychain. The successful live-download confirmation came from the user.
- This work did not add Android registration, Widevine, unencrypted MPEG processing, broader RSA key import, or replacement of the URL embedded in opaque native resume data. Existing chapter-flattening behavior was retained.
