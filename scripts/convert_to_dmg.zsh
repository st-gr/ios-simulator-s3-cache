#!/bin/zsh
# =============================================================================
# Convert/Prepare iOS Simulator Runtime for Import
# =============================================================================
# This script handles various runtime archive formats and prepares them for
# import with: xcrun simctl runtime add <file>.dmg
#
# Supported input formats:
#   - .dmg / .sparseimage (disk images - can be imported directly)
#   - .tar.gz (tarball - extracts and creates DMG)
#   - .cpio.gz (ditto archive - extracts and creates DMG)
#   - .cpio (uncompressed - macOS Safari auto-extracts .gz)
#
# Usage:
#   ./convert_to_dmg.zsh <input_file> [output.dmg]
#
# Examples:
#   ./convert_to_dmg.zsh iphonesimulator_26.1_23B86.dmg           # Already a DMG
#   ./convert_to_dmg.zsh iphonesimulator_26.1_23B86.sparseimage   # Convert to DMG
#   ./convert_to_dmg.zsh iphonesimulator_26.1_23B86.tar.gz        # Extract + DMG
#   ./convert_to_dmg.zsh iphonesimulator_26.1_23B86.cpio.gz       # Extract + DMG
# =============================================================================

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

print_step() {
    echo "${GREEN}==>${NC} $1"
}

print_warning() {
    echo "${YELLOW}Warning:${NC} $1"
}

print_error() {
    echo "${RED}Error:${NC} $1" >&2
}

# Check arguments
if [[ $# -lt 1 ]]; then
    echo "Usage: $0 <input_file> [output.dmg]"
    echo ""
    echo "Converts/prepares an iOS simulator runtime for import."
    echo "Supports: .dmg, .sparseimage, .tar.gz, .cpio.gz"
    echo ""
    echo "Import with: xcrun simctl runtime add <file>.dmg"
    exit 1
fi

INPUT_FILE="$1"
if [[ ! -f "$INPUT_FILE" ]]; then
    print_error "Input file not found: $INPUT_FILE"
    exit 1
fi

# Determine input type and output filename
INPUT_EXT="${INPUT_FILE##*.}"
INPUT_BASENAME="${INPUT_FILE%.*}"

# Handle double extensions like .tar.gz or .cpio.gz
if [[ "$INPUT_FILE" == *.tar.gz ]]; then
    INPUT_EXT="tar.gz"
    INPUT_BASENAME="${INPUT_FILE%.tar.gz}"
elif [[ "$INPUT_FILE" == *.cpio.gz ]]; then
    INPUT_EXT="cpio.gz"
    INPUT_BASENAME="${INPUT_FILE%.cpio.gz}"
fi

if [[ $# -ge 2 ]]; then
    OUTPUT_FILE="$2"
else
    OUTPUT_FILE="${INPUT_BASENAME}.dmg"
fi

# Handle based on input type
case "$INPUT_EXT" in
    dmg)
        # Already a DMG - just verify and inform
        print_step "Input is already a DMG file"
        echo ""
        echo "You can import it directly with:"
        echo "    ${GREEN}xcrun simctl runtime add \"$INPUT_FILE\"${NC}"
        echo ""
        echo "Or copy to output location:"
        if [[ "$INPUT_FILE" != "$OUTPUT_FILE" ]]; then
            cp "$INPUT_FILE" "$OUTPUT_FILE"
            echo "    Copied to: $OUTPUT_FILE"
        fi
        exit 0
        ;;

    sparseimage|sparsebundle)
        # Convert sparse image to DMG
        print_step "Converting $INPUT_EXT to DMG..."
        echo "    Input: $INPUT_FILE"
        echo "    Output: $OUTPUT_FILE"
        echo ""

        hdiutil convert "$INPUT_FILE" -format ULFO -o "$OUTPUT_FILE"
        echo ""
        print_step "Conversion complete!"
        echo ""
        echo "Import with:"
        echo "    ${GREEN}xcrun simctl runtime add \"$OUTPUT_FILE\"${NC}"
        exit 0
        ;;

    tar.gz|cpio.gz|cpio)
        # Need to extract and create DMG
        print_step "Processing archive: $INPUT_FILE"
        ;;

    *)
        print_error "Unsupported file format: .$INPUT_EXT"
        echo "Supported formats: .dmg, .sparseimage, .tar.gz, .cpio.gz, .cpio"
        exit 1
        ;;
esac

# For archives, extract to temp directory
TEMP_DIR=$(mktemp -d)
trap "rm -rf '$TEMP_DIR'" EXIT

print_step "Extracting archive..."
echo "    Destination: $TEMP_DIR"
echo ""

# Extract based on format
if [[ "$INPUT_EXT" == "cpio.gz" ]]; then
    print_step "Detected cpio.gz format (created by ditto)"
    ditto -x -z "$INPUT_FILE" "$TEMP_DIR"
elif [[ "$INPUT_EXT" == "cpio" ]]; then
    print_step "Detected cpio format (macOS may have auto-extracted .gz)"
    # Convert to absolute path before cd
    ABS_INPUT="$(cd "$(dirname "$INPUT_FILE")" && pwd)/$(basename "$INPUT_FILE")"
    (cd "$TEMP_DIR" && cpio -idmv < "$ABS_INPUT" 2>&1 | awk 'NR % 500 == 0 {print "    Extracted "NR" files..."}')
else
    print_step "Detected tar.gz format"
    tar -xzf "$INPUT_FILE" -C "$TEMP_DIR" 2>&1 | awk 'NR % 500 == 0 {print "    Extracted "NR" files..."}'
fi

echo ""

# Find the .simruntime bundle
RUNTIME_BUNDLE=$(find "$TEMP_DIR" -name "*.simruntime" -type d | head -1)

if [[ -z "$RUNTIME_BUNDLE" ]]; then
    print_error "No .simruntime bundle found in archive"
    exit 1
fi

RUNTIME_NAME=$(basename "$RUNTIME_BUNDLE" .simruntime)
print_step "Found runtime: $RUNTIME_NAME"

# Get extracted size
EXTRACTED_SIZE=$(du -sh "$RUNTIME_BUNDLE" 2>/dev/null | cut -f1)
echo "    Size: $EXTRACTED_SIZE"
echo ""

print_step "Creating DMG: $OUTPUT_FILE"
echo "    Using ULFO (lzfse) compression..."
echo ""

# Create DMG with ULFO compression
hdiutil create \
    -volname "$RUNTIME_NAME" \
    -srcfolder "$RUNTIME_BUNDLE" \
    -ov \
    -format ULFO \
    "$OUTPUT_FILE"

echo ""

if [[ -f "$OUTPUT_FILE" ]]; then
    DMG_SIZE=$(ls -lh "$OUTPUT_FILE" | awk '{print $5}')
    print_step "DMG created successfully!"
    echo ""
    echo "    Output: $OUTPUT_FILE"
    echo "    Size:   $DMG_SIZE"
    echo ""
    echo "To import the runtime, run:"
    echo "    ${GREEN}xcrun simctl runtime add \"$OUTPUT_FILE\"${NC}"
    echo ""
    echo "Or:"
    echo "    ${GREEN}xcodebuild -importPlatform \"$OUTPUT_FILE\"${NC}"
else
    print_error "Failed to create DMG"
    exit 1
fi
