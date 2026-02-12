# iOS Simulator S3 Cache

A GitHub Actions workflow that exports Apple iOS simulator runtimes to S3 for caching and distribution.

## Why Use This?

### Workaround for Xcode Download Failures

Xcode's built-in simulator download often fails with errors like:

```
Download failed due to a bad URL. (Catalog download for com.apple.MobileAsset.iOSSimulatorRuntime)
Domain: com.apple.MobileAssetError.Download
Code: 49
```

![Xcode download failure](docs/images/XCode-26-1-cannot-download-iOS-26-1-Simulator-23B86.png)

This workflow **bypasses Apple's flaky download servers** by exporting pre-installed runtimes from GitHub's macOS runners, which already have multiple simulator versions ready to use.

### CI/CD Optimization

- **Avoid repeated downloads**: Cache simulator runtimes in your own S3 bucket
- **Faster pipeline startup**: Import from S3 instead of downloading from Apple
- **Reliable builds**: No more failed builds due to Apple server issues
- **Version control**: Keep specific runtime versions available even after Apple removes them

## Prerequisites

### 1. Configure GitHub Secrets

Navigate to your repository **Settings → Secrets and variables → Actions** and add the following secrets:

| Secret | Required | Description | Example |
|--------|----------|-------------|---------|
| `AWS_ACCESS_KEY_ID` | Yes | AWS IAM access key | `AKIAIOSFODNN7EXAMPLE` |
| `AWS_SECRET_ACCESS_KEY` | Yes | AWS IAM secret key | `wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY` |
| `AWS_REGION` | Yes | AWS region for S3 bucket | `us-east-1` |
| `S3_BUCKET` | Yes | S3 bucket name | `my-company-artifacts` |
| `S3_PREFIX` | Yes | Path prefix in bucket | `apple-platforms/` |
| `AWS_SESSION_TOKEN` | No | Session token (if using temporary credentials) | — |

### 2. S3 Bucket Permissions

Ensure your AWS IAM user/role has these S3 permissions on the target bucket:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:PutObject",
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::my-company-artifacts",
        "arn:aws:s3:::my-company-artifacts/*"
      ]
    }
  ]
}
```

## How to Run the Workflow

### Step 1: Navigate to Actions

1. Go to your GitHub repository
2. Click the **Actions** tab
3. In the left sidebar, click **Export Apple iOS Simulator Runtime**

### Step 2: Trigger the Workflow

1. Click the **Run workflow** dropdown button (right side)
2. Configure the inputs:

| Input | Default | Description |
|-------|---------|-------------|
| **runtime_version** | `18.6` | iOS version to download (e.g., `18.5`, `18.6`, `17.5`) |
| **runtime_build** | `22G86` | Build identifier (must match exactly for preinstalled mode) |
| **allow_fallback** | `true` | If specific version fails, download latest available |
| **export_preinstalled** | `true` | Export exact build from runner's pre-installed runtimes |

3. Click the green **Run workflow** button

### Step 3: Monitor Progress

The workflow will:
1. Select the best available Xcode version (prefers 16.4)
2. Print system diagnostics
3. Attempt to download the requested iOS runtime (3 retries)
4. If download fails and fallback is enabled, download latest compatible
5. Generate SHA256 checksums and manifest
6. Upload artifacts to S3
7. Upload logs to S3 (even on failure)

## Input Parameters

### runtime_version

The iOS simulator runtime version to download.

```
Examples: "18.6", "18.5", "18.4", "17.5"
```

> **Note:** The `-buildVersion` flag is best-effort and may not work on all Xcode versions. If the specific version is unavailable, enable `allow_fallback` to download the latest compatible runtime.

### runtime_build

The build identifier for the runtime (e.g., `22G86` for iOS 18.6).

This is primarily used for:
- S3 path organization
- Manifest metadata
- Artifact naming verification

### allow_fallback

When `true` (default), if the specific `runtime_version` cannot be downloaded, the workflow will attempt to download whatever runtime is latest/compatible with the selected Xcode.

Set to `false` if you need a specific version and want the workflow to fail rather than download a different version.

### export_preinstalled

**This is the key setting for getting exact build numbers.**

| Value | Behavior |
|-------|----------|
| `true` (default) | Packages the **exact pre-installed runtime** from the runner by build number |
| `false` | Downloads via `xcodebuild -downloadPlatform` (build number is best-effort, may differ) |

**Use `export_preinstalled: true`** when you need a specific build (e.g., `23B86` not `23B80`).

**Use `export_preinstalled: false`** when you want the latest runtime from Apple's servers.

## Output Structure

### S3 Path Format

```
s3://{BUCKET}/{PREFIX}/xcode-{XCODE_VER}-{XCODE_BUILD}/ios-runtime-{IOS_VER}-{IOS_BUILD}/run-{RUN_ID}/
├── *.cpio.gz                # Simulator runtime archive (ditto format)
├── manifest.json            # Metadata about the run
└── logs/
    ├── diagnostics.log      # System info, SDK list, etc.
    └── xcodebuild-download.log # Download command output
```

### Example S3 Path

```
s3://my-company-artifacts/apple-platforms/xcode-16.4-16F6/ios-runtime-18.6-22G86/run-12345678901/
```

### Manifest File

The `manifest.json` contains:

```json
{
  "workflow_run_id": "12345678901",
  "workflow_run_number": "42",
  "timestamp": "2025-01-15T10:30:00Z",
  "repository": "myorg/xcode-sim",
  "xcode_version": "16.4",
  "xcode_build": "16F6",
  "runtime_requested": "18.6-22G86",
  "runtime_actual": "18.6-22G86",
  "status": "success",
  "fallback_used": false,
  "artifact_count": 1,
  "artifacts": [
    {
      "filename": "iphonesimulator_18.6_22G86.cpio.gz",
      "size_bytes": 7654321000,
      "sha256": "a1b2c3d4e5f6..."
    }
  ]
}
```

## Available Runtimes on macos-15

> **Last verified:** February 11, 2026
> **Runner:** macos-15 (macOS 15.7.3, Xcode 16.4 Build 16F6)

The `macos-15` runner has these simulator runtimes pre-installed:

### iOS
| Version | Build | Input Parameters |
|---------|-------|------------------|
| iOS 26.2 | 23C54 | `runtime_version: 26.2`, `runtime_build: 23C54` |
| iOS 26.1 | 23B86 | `runtime_version: 26.1`, `runtime_build: 23B86` |
| iOS 18.6 | 22G86 | `runtime_version: 18.6`, `runtime_build: 22G86` |
| iOS 18.5 | 22F77 | `runtime_version: 18.5`, `runtime_build: 22F77` |

### tvOS
| Version | Build |
|---------|-------|
| tvOS 26.2 | 23K51 |
| tvOS 26.1 | 23J579 |
| tvOS 18.5 | 22L572 |

### watchOS
| Version | Build |
|---------|-------|
| watchOS 26.2 | 23S303 |
| watchOS 26.1 | 23S36 |
| watchOS 11.5 | 22T572 |

### visionOS (xrOS)
| Version | Build |
|---------|-------|
| xrOS 26.2 | 23N301 |
| xrOS 26.1 | 23N47 |
| xrOS 2.5 | 22O473 |
| xrOS 2.4 | 22O237 |
| xrOS 2.3 | 22N895 |

> **Note:** This workflow currently targets iOS. To export other platforms, modify the `-downloadPlatform` parameter in the workflow.

## Common Scenarios

### Download iOS 18.6 Runtime (Default)

Just click **Run workflow** with default values.

### Download iOS 26.1 Runtime

```
runtime_version: 26.1
runtime_build: 23B86
allow_fallback: true
```

### Download iOS 18.5 Runtime

```
runtime_version: 18.5
runtime_build: 22F77
allow_fallback: true
```

### Download Specific Version (Fail if Unavailable)

```
runtime_version: 26.2
runtime_build: 23C54
allow_fallback: false
```

### Download Latest Available Runtime

```
runtime_version: latest
runtime_build: unknown
allow_fallback: true
```

> The workflow will download whatever runtime is compatible with the selected Xcode.

## Troubleshooting

### Workflow fails with "Failed to download iOS simulator runtime"

**Causes:**
- The requested `runtime_version` is not available for the Xcode version on the runner
- Network issues connecting to Apple's servers
- Apple's download servers are temporarily unavailable

**Solutions:**
1. Check the logs in S3 (`logs/xcodebuild-download.log`)
2. Enable `allow_fallback: true` to download an available version
3. Try a different `runtime_version` that matches your Xcode
4. Re-run the workflow (transient network issues)

### No artifacts uploaded to S3

**Check:**
1. AWS credentials are correctly configured in secrets
2. S3 bucket exists and IAM permissions are correct
3. `S3_BUCKET` secret doesn't include `s3://` prefix (just the bucket name)

### Wrong Xcode version selected

The workflow selects Xcode in this priority:
1. Xcode 16.4 (`/Applications/Xcode_16.4.app`)
2. Xcode 26.2 (`/Applications/Xcode_26.2.app`)
3. Any Xcode 16.x
4. Default system Xcode

Check the **Select Xcode version** step output to see what was selected.

### Runtime version doesn't match requested

The `-buildVersion` flag is **best-effort** and may be ignored by some Xcode versions. If `fallback_used: true` in the manifest, the workflow downloaded a different version than requested.

## Using Downloaded Runtimes

The workflow exports runtimes as `.cpio.gz` archives (created with `ditto` for proper macOS permission handling). Use the included conversion script to create a DMG for import.

### Quick Start

```bash
# 1. Download the archive from S3
aws s3 cp s3://my-bucket/apple-platforms/xcode-26.1-17B55/ios-runtime-26.1-23B86/run-12345/iphonesimulator_26.1_23B86.cpio.gz ./

# 2. Convert to DMG using the included script
./scripts/convert_to_dmg.zsh iphonesimulator_26.1_23B86.cpio.gz

# 3. Import the runtime
xcrun simctl runtime add iphonesimulator_26.1_23B86.dmg

# 4. Verify
xcrun simctl runtime list
```

### Manual Conversion (without script)

```bash
# Extract the archive (ditto format)
mkdir -p /tmp/runtime-extract
ditto -x -z iphonesimulator_26.1_23B86.cpio.gz /tmp/runtime-extract

# Create DMG from the .simruntime bundle
SIMRT=$(find /tmp/runtime-extract -name "*.simruntime" -type d | head -1)
hdiutil create -volname "iOS 26.1" \
  -srcfolder "$SIMRT" \
  -ov -format ULFO \
  iphonesimulator_26.1_23B86.dmg

# Import
xcrun simctl runtime add iphonesimulator_26.1_23B86.dmg
```

### Fix Xcode "Download Failed" Errors

When Xcode refuses to download a simulator runtime (Error Code 49), import from your S3 cache instead:

```bash
# Download and convert
aws s3 cp s3://my-bucket/apple-platforms/.../iphonesimulator_26.1_23B86.cpio.gz ./
./scripts/convert_to_dmg.zsh iphonesimulator_26.1_23B86.cpio.gz

# Import (bypasses Apple's download servers entirely)
xcrun simctl runtime add iphonesimulator_26.1_23B86.dmg
```

### Use in CI/CD Pipeline

```yaml
- name: Download and import iOS runtime from S3
  run: |
    # Download archive
    aws s3 cp s3://my-bucket/apple-platforms/xcode-26.1-17B55/ios-runtime-26.1-23B86/run-latest/*.cpio.gz ./runtime.cpio.gz

    # Extract (ditto format) and create DMG
    mkdir -p /tmp/rt && ditto -x -z runtime.cpio.gz /tmp/rt
    SIMRT=$(find /tmp/rt -name "*.simruntime" -type d | head -1)
    hdiutil create -volname "iOS Runtime" -srcfolder "$SIMRT" -ov -format ULFO runtime.dmg

    # Import
    xcrun simctl runtime add runtime.dmg

- name: Run tests
  run: xcodebuild test -scheme MyApp -destination 'platform=iOS Simulator,name=iPhone 15,OS=26.1'
```

## Workflow File Location

```
.github/workflows/export-apple-platform.yml
```

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Attribution Notice

This project was generated using [Claude Code](https://claude.ai/claude-code) with the Anthropic Opus 4.5 model.

As this code was produced by a large language model (LLM), it is impossible to provide proper attribution to the many open source developers whose publicly shared work contributed to the model's training data. The LLM was trained on vast amounts of publicly available code and documentation under various licenses, and it is not possible to trace which specific sources influenced any particular output or to comply with the attribution requirements of those original licenses.

If you recognize patterns or approaches from your own open source work in this codebase and would like acknowledgment, please open an issue.
